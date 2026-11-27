import 'dart:io';
import 'dart:typed_data';

import 'package:record/record.dart';

class PreparedRecordingTarget {
  const PreparedRecordingTarget({
    required this.path,
    required this.config,
    required this.mimeType,
    required this.filename,
  });

  final String path;
  final RecordConfig config;
  final String mimeType;
  final String filename;
}

Future<PreparedRecordingTarget> prepareRecordingTarget(
  AudioRecorder recorder,
) async {
  final fileName = 'daily_msg_${DateTime.now().millisecondsSinceEpoch}.m4a';
  final path = '${Directory.systemTemp.path}${Platform.pathSeparator}$fileName';
  return PreparedRecordingTarget(
    path: path,
    config: const RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: 64000,
      sampleRate: 22050,
      numChannels: 1,
    ),
    mimeType: 'audio/mp4',
    filename: fileName,
  );
}

Future<Uint8List> readRecordedAudioBytes(String path) async {
  final file = File(path);
  final bytes = await file.readAsBytes();
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
  return bytes;
}
