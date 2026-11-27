import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meds_reminder/models/alarm_preference.dart';
import 'package:meds_reminder/services/alarm_preference_api.dart';
import 'package:meds_reminder/services/alarm_sound_service.dart';
import 'package:meds_reminder/services/daily_voice_controller.dart';
import 'package:meds_reminder/widgets/alarm_preference_sheet.dart';

http.Response _jsonResponse(dynamic data, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(data)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

class FakeAlarmSoundGateway implements AlarmSoundGateway {
  AlarmSoundMode? lastMode;
  String? lastPresetId;
  int? lastFadeInSec;
  String? lastCustomPath;
  String? lastVoicePath;
  String? cachedVoiceUpdatedAt;
  Uint8List? savedVoiceBytes;

  @override
  Future<String?> getVoiceAlarmUpdatedAt() async => cachedVoiceUpdatedAt;

  @override
  Future<String?> importCustomAlarmAudio(String sourcePath) async =>
      '/app/files/alarms/custom_alarm.audio';

  @override
  Future<String?> saveVoiceAlarmAudio(
    Uint8List bytes,
    String? voiceUpdatedAt,
  ) async {
    savedVoiceBytes = bytes;
    cachedVoiceUpdatedAt = voiceUpdatedAt;
    return '/app/files/alarms/caregiver_voice.audio';
  }

  @override
  Future<void> setAlarmPreference({
    required AlarmSoundMode mode,
    String? presetId,
    int fadeInSec = 0,
    String? customFilePath,
    String? voiceFilePath,
    String? voiceUpdatedAt,
  }) async {
    lastMode = mode;
    lastPresetId = presetId;
    lastFadeInSec = fadeInSec;
    if (customFilePath != null) lastCustomPath = customFilePath;
    if (voiceFilePath != null) lastVoicePath = voiceFilePath;
  }
}

class FakePreviewPlayer implements DailyVoicePlayer {
  final _playingCtrl = StreamController<bool>.broadcast();
  final _posCtrl = StreamController<Duration>.broadcast();
  final _durCtrl = StreamController<Duration>.broadcast();
  final _doneCtrl = StreamController<void>.broadcast();

  String? lastAssetPath;
  Uint8List? lastBytes;
  bool stopped = false;

  @override
  Stream<bool> get playingStream => _playingCtrl.stream;

  @override
  Stream<Duration> get positionStream => _posCtrl.stream;

  @override
  Stream<Duration> get durationStream => _durCtrl.stream;

  @override
  Stream<void> get completeStream => _doneCtrl.stream;

  @override
  Future<void> playAsset(String assetPath) async {
    lastAssetPath = assetPath;
    _playingCtrl.add(true);
  }

  @override
  Future<void> playFile(String filePath) async {
    _playingCtrl.add(true);
  }

  @override
  Future<void> playBytes(Uint8List bytes, {String? mimeType}) async {
    lastBytes = bytes;
    _playingCtrl.add(true);
  }

  @override
  Future<void> pause() async => _playingCtrl.add(false);

  @override
  Future<void> resume() async => _playingCtrl.add(true);

  @override
  Future<void> stop() async {
    stopped = true;
    _playingCtrl.add(false);
  }

  @override
  Future<void> dispose() async {
    await _playingCtrl.close();
    await _posCtrl.close();
    await _durCtrl.close();
    await _doneCtrl.close();
  }
}

class FakeVoiceRecorder implements DailyVoiceRecorder {
  final _ampCtrl = StreamController<double>.broadcast();
  bool started = false;

  @override
  Stream<double> get amplitudeStream => _ampCtrl.stream;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start() async {
    started = true;
  }

  @override
  Future<DailyVoiceClip?> stop(double elapsedSec) async => DailyVoiceClip(
    bytes: Uint8List.fromList([7, 8, 9]),
    mimeType: 'audio/mp4',
    filename: 'alarm_voice.m4a',
    durationSec: elapsedSec.clamp(0.5, 10.0),
  );

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {
    await _ampCtrl.close();
  }
}

void main() {
  group('AlarmPreferenceApi & SyncService tests', () {
    test('sync downloads caregiver voice only when remote timestamp changes', () async {
      var voiceFetchCount = 0;
      const remoteStamp = '2026-11-27T10:00:00.000Z';

      final api = AlarmPreferenceApi(
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/alarm-preferences') {
            return _jsonResponse({
              'patientId': 'pat-1',
              'mode': 'CAREGIVER_VOICE',
              'presetId': null,
              'fadeInSec': 5,
              'hasVoiceAudio': true,
              'voiceUrl': '/api/v1/alarm-preferences/voice?patientId=pat-1',
              'voiceDurationSec': 9,
              'voiceUpdatedAt': remoteStamp,
              'vipUnlocked': true,
            });
          }
          if (request.url.path == '/api/v1/alarm-preferences/voice') {
            voiceFetchCount++;
            return http.Response.bytes([1, 2, 3, 4], 200);
          }
          return _jsonResponse({'message': 'Not found'}, 404);
        }),
      );

      final gateway = FakeAlarmSoundGateway();
      final sync = AlarmSoundSyncService(api: api, gateway: gateway);

      // First sync downloads bytes and caches stamp
      await sync.syncFromRemoteToDevice();
      expect(voiceFetchCount, 1);
      expect(gateway.savedVoiceBytes, equals([1, 2, 3, 4]));
      expect(gateway.lastMode, AlarmSoundMode.caregiverVoice);
      expect(gateway.lastFadeInSec, 5);

      // Second sync with same timestamp skips re-download
      await sync.syncFromRemoteToDevice();
      expect(voiceFetchCount, 1);
    });
  });

  group('AlarmPreferenceCard & Sheet widget tests', () {
    testWidgets('locks preset options when vipUnlocked is false for patient', (
      tester,
    ) async {
      final api = AlarmPreferenceApi(
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/alarm-preferences') {
            return _jsonResponse({
              'patientId': 'pat-1',
              'mode': 'SYSTEM',
              'presetId': null,
              'fadeInSec': 0,
              'hasVoiceAudio': false,
              'vipUnlocked': false,
            });
          }
          return _jsonResponse({}, 404);
        }),
      );
      final gateway = FakeAlarmSoundGateway();
      final sync = AlarmSoundSyncService(api: api, gateway: gateway);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AlarmPreferenceCard(
              patientId: 'pat-1',
              api: api,
              syncService: sync,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open-alarm-preference-button')));
      await tester.pumpAndSettle();

      expect(find.text('VIP'), findsAtLeastNWidgets(1));

      await tester.tap(find.byKey(const Key('alarm-mode-preset')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('nâng cấp Premium để mở khóa'),
        findsOneWidget,
      );
    });

    testWidgets(
      'patient with inherited VIP selects preset, previews sound, saves, and syncs native gateway',
      (tester) async {
        final fakePlayer = FakePreviewPlayer();
        final gateway = FakeAlarmSoundGateway();

        final api = AlarmPreferenceApi(
          client: MockClient((request) async {
            if (request.url.path == '/api/v1/alarm-preferences' &&
                request.method == 'GET') {
              return _jsonResponse({
                'patientId': 'pat-1',
                'mode': 'SYSTEM',
                'presetId': null,
                'fadeInSec': 0,
                'hasVoiceAudio': false,
                'vipUnlocked': true,
              });
            }
            if (request.url.path == '/api/v1/alarm-preferences' &&
                request.method == 'PUT') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              return _jsonResponse({
                'patientId': 'pat-1',
                'mode': body['mode'],
                'presetId': body['presetId'],
                'fadeInSec': body['fadeInSec'],
                'hasVoiceAudio': false,
                'vipUnlocked': true,
              });
            }
            return _jsonResponse({}, 404);
          }),
        );
        final sync = AlarmSoundSyncService(api: api, gateway: gateway);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AlarmPreferenceCard(
                patientId: 'pat-1',
                api: api,
                syncService: sync,
                playerFactory: () => fakePlayer,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('VIP'), findsOneWidget);

        await tester.tap(find.byKey(const Key('open-alarm-preference-button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('alarm-mode-preset')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('alarm-preset-warm_piano')),
        );
        await tester.tap(find.byKey(const Key('alarm-preset-warm_piano')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('preview-preset-warm_piano')));
        await tester.pumpAndSettle();
        expect(fakePlayer.lastAssetPath, 'sounds/warm_piano.wav');

        await tester.ensureVisible(
          find.byKey(const Key('alarm-fade-in-switch')),
        );
        await tester.tap(find.byKey(const Key('alarm-fade-in-switch')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('alarm-save-preference-button')),
        );
        await tester.tap(
          find.byKey(const Key('alarm-save-preference-button')),
        );
        await tester.pumpAndSettle();

        expect(gateway.lastMode, AlarmSoundMode.preset);
        expect(gateway.lastPresetId, 'warm_piano');
        expect(gateway.lastFadeInSec, 5);
        expect(find.textContaining('Giai điệu Piano ấm'), findsOneWidget);
      },
    );

    testWidgets(
      'caregiver VIP records 10s voice ringtone and uploads for patient',
      (tester) async {
        final fakeRecorder = FakeVoiceRecorder();
        final gateway = FakeAlarmSoundGateway();
        var putHit = false;

        final api = AlarmPreferenceApi(
          client: MockClient((request) async {
            if (request.url.path == '/api/v1/alarm-preferences' &&
                request.method == 'GET') {
              return _jsonResponse({
                'patientId': 'pat-1',
                'mode': 'SYSTEM',
                'presetId': null,
                'fadeInSec': 0,
                'hasVoiceAudio': false,
                'vipUnlocked': true,
              });
            }
            if (request.url.path == '/api/v1/alarm-preferences' &&
                request.method == 'PUT') {
              putHit = true;
              return _jsonResponse({
                'patientId': 'pat-1',
                'mode': 'CAREGIVER_VOICE',
                'presetId': null,
                'fadeInSec': 0,
                'hasVoiceAudio': true,
                'voiceUrl': '/api/v1/alarm-preferences/voice?patientId=pat-1',
                'voiceDurationSec': 10,
                'voiceUpdatedAt': '2026-11-27T11:00:00.000Z',
                'vipUnlocked': true,
              });
            }
            return _jsonResponse({}, 404);
          }),
        );
        final sync = AlarmSoundSyncService(api: api, gateway: gateway);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AlarmPreferenceCard(
                patientId: 'pat-1',
                patientName: 'Bố Hùng',
                isCaregiverView: true,
                api: api,
                syncService: sync,
                recorderFactory: () => fakeRecorder,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open-alarm-preference-button')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(const Key('alarm-mode-voice')));
        await tester.tap(find.byKey(const Key('alarm-mode-voice')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('alarm-record-voice-button')),
        );
        await tester.tap(find.byKey(const Key('alarm-record-voice-button')));
        await tester.pump();
        expect(fakeRecorder.started, isTrue);

        await tester.pump(const Duration(seconds: 10, milliseconds: 200));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('alarm-preview-voice-button')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const Key('alarm-save-preference-button')),
        );
        await tester.tap(
          find.byKey(const Key('alarm-save-preference-button')),
        );
        await tester.pumpAndSettle();

        expect(putHit, isTrue);
        expect(find.textContaining('Giọng nói người thân'), findsOneWidget);
      },
    );
  });
}
