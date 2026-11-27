import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/alarm_preference.dart';
import 'alarm_preference_api.dart';

abstract class AlarmSoundGateway {
  Future<void> setAlarmPreference({
    required AlarmSoundMode mode,
    String? presetId,
    int fadeInSec = 0,
    String? customFilePath,
    String? voiceFilePath,
    String? voiceUpdatedAt,
  });

  Future<String?> importCustomAlarmAudio(String sourcePath);

  Future<String?> saveVoiceAlarmAudio(Uint8List bytes, String? voiceUpdatedAt);

  Future<String?> getVoiceAlarmUpdatedAt();
}

class MethodChannelAlarmSoundGateway implements AlarmSoundGateway {
  static const MethodChannel _channel = MethodChannel(
    'com.medsreminder/wake_lock',
  );

  bool get _isAndroid =>
      !kIsWeb &&
      Platform.isAndroid &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  Future<void> setAlarmPreference({
    required AlarmSoundMode mode,
    String? presetId,
    int fadeInSec = 0,
    String? customFilePath,
    String? voiceFilePath,
    String? voiceUpdatedAt,
  }) async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('setAlarmPreference', {
      'mode': mode.apiValue,
      'presetId': presetId,
      'fadeInSec': fadeInSec,
      'customFilePath': customFilePath,
      'voiceFilePath': voiceFilePath,
      'voiceUpdatedAt': voiceUpdatedAt,
    });
  }

  @override
  Future<String?> importCustomAlarmAudio(String sourcePath) async {
    if (!_isAndroid) return sourcePath;
    return _channel.invokeMethod<String>('importCustomAlarmAudio', {
      'sourcePath': sourcePath,
    });
  }

  @override
  Future<String?> saveVoiceAlarmAudio(
    Uint8List bytes,
    String? voiceUpdatedAt,
  ) async {
    if (!_isAndroid) return null;
    return _channel.invokeMethod<String>('saveVoiceAlarmAudio', {
      'bytes': bytes,
      'voiceUpdatedAt': voiceUpdatedAt,
    });
  }

  @override
  Future<String?> getVoiceAlarmUpdatedAt() async {
    if (!_isAndroid) return null;
    return _channel.invokeMethod<String>('getVoiceAlarmUpdatedAt');
  }
}

class AlarmSoundSyncService {
  AlarmSoundSyncService({
    AlarmPreferenceApi? api,
    AlarmSoundGateway? gateway,
  }) : _api = api ?? AlarmPreferenceApi(),
       _gateway = gateway ?? MethodChannelAlarmSoundGateway();

  final AlarmPreferenceApi _api;
  final AlarmSoundGateway _gateway;

  void close() => _api.close();

  Future<void> syncFromRemoteToDevice({String? patientId}) async {
    try {
      final pref = await _api.getPreference(patientId: patientId);
      await applyPreferenceToDevice(pref, patientId: patientId);
    } catch (e) {
      debugPrint('AlarmSoundSyncService sync skipped: $e');
    }
  }

  Future<void> applyPreferenceToDevice(
    AlarmPreference pref, {
    String? patientId,
    String? customFilePath,
  }) async {
    String? voicePath;
    final remoteVoiceStamp = pref.voiceUpdatedAt?.toIso8601String();
    if (pref.mode == AlarmSoundMode.caregiverVoice && pref.hasVoiceAudio) {
      final cachedStamp = await _gateway.getVoiceAlarmUpdatedAt();
      if (cachedStamp == null || cachedStamp != remoteVoiceStamp) {
        final bytes = await _api.fetchVoiceBytes(
          patientId: patientId ?? pref.patientId,
        );
        voicePath = await _gateway.saveVoiceAlarmAudio(bytes, remoteVoiceStamp);
      }
    }

    await _gateway.setAlarmPreference(
      mode: pref.mode,
      presetId: pref.presetId?.id,
      fadeInSec: pref.fadeInSec,
      customFilePath: customFilePath,
      voiceFilePath: voicePath,
      voiceUpdatedAt: remoteVoiceStamp,
    );
  }

  Future<String?> importLocalFile(String sourcePath) =>
      _gateway.importCustomAlarmAudio(sourcePath);
}
