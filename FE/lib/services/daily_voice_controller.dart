import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

import 'daily_audio_platform.dart';

class DailyVoiceClip {
  const DailyVoiceClip({
    required this.bytes,
    required this.mimeType,
    required this.filename,
    required this.durationSec,
  });

  final Uint8List bytes;
  final String mimeType;
  final String filename;
  final double durationSec;
}

abstract class DailyVoiceRecorder {
  Future<bool> hasPermission();
  Future<void> start();
  Future<DailyVoiceClip?> stop(double elapsedSec);
  Future<void> cancel();
  Stream<double> get amplitudeStream;
  Future<void> dispose();
}

abstract class DailyVoicePlayer {
  Stream<bool> get playingStream;
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<void> get completeStream;
  Future<void> playBytes(Uint8List bytes, {String? mimeType});
  Future<void> playAsset(String assetPath) async {}
  Future<void> playFile(String filePath) async {}
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

class PluginDailyVoiceRecorder implements DailyVoiceRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();
  StreamSubscription<Amplitude>? _ampSub;
  PreparedRecordingTarget? _currentTarget;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    final target = await prepareRecordingTarget(_recorder);
    _currentTarget = target;
    await _ampSub?.cancel();
    await _recorder.start(target.config, path: target.path);
    _ampSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 120))
        .listen((amp) {
          final normalized = ((amp.current + 50) / 50).clamp(0.08, 1.0);
          if (!_amplitudeController.isClosed) {
            _amplitudeController.add(normalized);
          }
        });
  }

  @override
  Future<DailyVoiceClip?> stop(double elapsedSec) async {
    await _ampSub?.cancel();
    _ampSub = null;
    final path = await _recorder.stop();
    final target = _currentTarget;
    _currentTarget = null;
    if (path == null || path.isEmpty || target == null) return null;

    final bytes = await readRecordedAudioBytes(path);
    if (bytes.isEmpty) return null;
    final clampedDuration = elapsedSec.clamp(0.5, 10.0);
    return DailyVoiceClip(
      bytes: bytes,
      mimeType: target.mimeType,
      filename: target.filename,
      durationSec: double.parse(clampedDuration.toStringAsFixed(1)),
    );
  }

  @override
  Future<void> cancel() async {
    await _ampSub?.cancel();
    _ampSub = null;
    _currentTarget = null;
    await _recorder.cancel();
  }

  @override
  Future<void> dispose() async {
    await _ampSub?.cancel();
    await _amplitudeController.close();
    await _recorder.dispose();
  }
}

class PluginDailyVoicePlayer implements DailyVoicePlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Stream<bool> get playingStream =>
      _player.onPlayerStateChanged.map((s) => s == PlayerState.playing);

  @override
  Stream<Duration> get positionStream => _player.onPositionChanged;

  @override
  Stream<Duration> get durationStream => _player.onDurationChanged;

  @override
  Stream<void> get completeStream => _player.onPlayerComplete;

  @override
  Future<void> playBytes(Uint8List bytes, {String? mimeType}) async {
    await _player.play(BytesSource(bytes, mimeType: mimeType));
  }

  @override
  Future<void> playAsset(String assetPath) async {
    await _player.play(AssetSource(assetPath));
  }

  @override
  Future<void> playFile(String filePath) async {
    await _player.play(DeviceFileSource(filePath));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}
