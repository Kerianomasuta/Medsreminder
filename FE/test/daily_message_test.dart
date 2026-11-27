import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meds_reminder/models/daily_message.dart';
import 'package:meds_reminder/screens/patient/patient_today_view.dart';
import 'package:meds_reminder/services/daily_message_api.dart';
import 'package:meds_reminder/services/daily_voice_controller.dart';
import 'package:meds_reminder/services/schedule_api.dart';
import 'package:meds_reminder/widgets/caregiver_daily_message_sheet.dart';
import 'package:meds_reminder/widgets/daily_sticky_note_card.dart';

http.Response _jsonResponse(dynamic data, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(data)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

class FakeDailyVoicePlayer implements DailyVoicePlayer {
  final _playingCtrl = StreamController<bool>.broadcast();
  final _positionCtrl = StreamController<Duration>.broadcast();
  final _durationCtrl = StreamController<Duration>.broadcast();
  final _completeCtrl = StreamController<void>.broadcast();

  Uint8List? lastPlayedBytes;
  bool paused = false;
  bool stopped = false;

  @override
  Stream<bool> get playingStream => _playingCtrl.stream;

  @override
  Stream<Duration> get positionStream => _positionCtrl.stream;

  @override
  Stream<Duration> get durationStream => _durationCtrl.stream;

  @override
  Stream<void> get completeStream => _completeCtrl.stream;

  @override
  Future<void> playBytes(Uint8List bytes, {String? mimeType}) async {
    lastPlayedBytes = bytes;
    paused = false;
    _playingCtrl.add(true);
    _durationCtrl.add(const Duration(seconds: 8));
    _positionCtrl.add(const Duration(seconds: 2));
  }

  @override
  Future<void> playAsset(String assetPath) async {
    paused = false;
    _playingCtrl.add(true);
  }

  @override
  Future<void> playFile(String filePath) async {
    paused = false;
    _playingCtrl.add(true);
  }

  @override
  Future<void> pause() async {
    paused = true;
    _playingCtrl.add(false);
  }

  @override
  Future<void> resume() async {
    paused = false;
    _playingCtrl.add(true);
  }

  @override
  Future<void> stop() async {
    stopped = true;
    _playingCtrl.add(false);
  }

  @override
  Future<void> dispose() async {
    await _playingCtrl.close();
    await _positionCtrl.close();
    await _durationCtrl.close();
    await _completeCtrl.close();
  }
}

class FakeDailyVoiceRecorder implements DailyVoiceRecorder {
  final _ampCtrl = StreamController<double>.broadcast();
  bool started = false;
  bool cancelled = false;
  bool permissionGranted = true;

  @override
  Stream<double> get amplitudeStream => _ampCtrl.stream;

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<void> start() async {
    started = true;
    _ampCtrl.add(0.6);
  }

  @override
  Future<DailyVoiceClip?> stop(double elapsedSec) async => DailyVoiceClip(
    bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
    mimeType: 'audio/mp4',
    filename: 'test_voice.m4a',
    durationSec: elapsedSec.clamp(0.5, 10.0),
  );

  @override
  Future<void> cancel() async {
    cancelled = true;
  }

  @override
  Future<void> dispose() async {
    await _ampCtrl.close();
  }
}

void main() {
  group('DailyMessageApi tests', () {
    test('getTodayForPatient parses list of sticky note & voice messages', () async {
      final api = DailyMessageApi(
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/daily-messages/today');
          return _jsonResponse({
            'date': '2026-11-27',
            'messages': [
              {
                'id': 'msg-1',
                'patientId': 'pat-1',
                'caregiverId': 'cg-1',
                'caregiverName': 'Con gái Lan',
                'targetDate': '2026-11-27',
                'text': 'Bố nhớ ăn sáng rồi uống thuốc nha!',
                'noteTheme': 'BUTTER',
                'hasAudio': true,
                'audioUrl': '/api/v1/daily-messages/msg-1/audio',
                'audioDurationSec': 8.5,
              },
            ],
          });
        }),
      );

      final messages = await api.getTodayForPatient();
      expect(messages, hasLength(1));
      expect(messages.first.caregiverName, 'Con gái Lan');
      expect(messages.first.noteTheme, DailyNoteTheme.butter);
      expect(messages.first.hasAudio, isTrue);
      expect(messages.first.audioDurationSec, 8.5);
    });
  });

  group('DailyStickyNoteSection widget tests', () {
    testWidgets(
      'renders Thông điệp hôm nay sticky note, plays 10s audio, and reacts with heart',
      (tester) async {
        var reactedHeart = false;
        var audioFetched = false;
        final fakePlayer = FakeDailyVoicePlayer();

        final api = DailyMessageApi(
          client: MockClient((request) async {
            if (request.url.path == '/api/v1/daily-messages/msg-1/audio') {
              audioFetched = true;
              return http.Response.bytes([10, 20, 30, 40], 200);
            }
            if (request.url.path == '/api/v1/daily-messages/msg-1/react') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              if (body['heart'] == true) {
                reactedHeart = true;
              }
              return _jsonResponse({
                'id': 'msg-1',
                'patientId': 'pat-1',
                'caregiverId': 'cg-1',
                'caregiverName': 'Con gái Lan',
                'targetDate': '2026-11-27',
                'text': 'Bố nhớ uống đủ nước nha!',
                'noteTheme': 'BUTTER',
                'hasAudio': true,
                'audioUrl': '/api/v1/daily-messages/msg-1/audio',
                'audioDurationSec': 9,
                'acknowledgedAt': '2026-11-27T08:15:00.000Z',
                'heartedAt': reactedHeart ? '2026-11-27T08:16:00.000Z' : null,
              });
            }
            return _jsonResponse({'message': 'Not found'}, 404);
          }),
        );

        final message = DailyMessage(
          id: 'msg-1',
          patientId: 'pat-1',
          caregiverId: 'cg-1',
          caregiverName: 'Con gái Lan',
          targetDate: '2026-11-27',
          text: 'Bố nhớ uống đủ nước nha!',
          noteTheme: DailyNoteTheme.butter,
          hasAudio: true,
          audioUrl: '/api/v1/daily-messages/msg-1/audio',
          audioDurationSec: 9,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: DailyStickyNoteSection(
                  messages: [message],
                  api: api,
                  playerFactory: () => fakePlayer,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Thông điệp hôm nay'), findsOneWidget);
        expect(find.text('Bố nhớ uống đủ nước nha!'), findsOneWidget);
        expect(find.text('Gửi tim cảm ơn'), findsOneWidget);

        await tester.tap(find.byKey(const Key('daily-note-play-button')));
        await tester.pumpAndSettle();

        expect(audioFetched, isTrue);
        expect(fakePlayer.lastPlayedBytes, equals([10, 20, 30, 40]));
        expect(find.text('Đã xem'), findsOneWidget);

        await tester.tap(find.byKey(const Key('daily-note-heart-button')));
        await tester.pumpAndSettle();

        expect(reactedHeart, isTrue);
        expect(find.text('Đã gửi tim cảm ơn'), findsOneWidget);
      },
    );

    testWidgets('supports navigating between multiple caregiver messages today', (
      tester,
    ) async {
      final api = DailyMessageApi(
        client: MockClient((_) async => _jsonResponse({})),
      );
      const msg1 = DailyMessage(
        id: 'm1',
        patientId: 'p1',
        caregiverId: 'c1',
        caregiverName: 'Anh Hai',
        targetDate: '2026-11-27',
        text: 'Sáng nay mẹ ăn phở chưa?',
      );
      const msg2 = DailyMessage(
        id: 'm2',
        patientId: 'p1',
        caregiverId: 'c2',
        caregiverName: 'Út Mai',
        targetDate: '2026-11-27',
        text: 'Chiều con ghé thăm mẹ nha.',
        noteTheme: DailyNoteTheme.mint,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: DailyStickyNoteSection(
                messages: const [msg1, msg2],
                api: api,
              ),
            ),
          ),
        ),
      );

      expect(find.text('1 / 2 lời nhắn'), findsOneWidget);
      expect(find.text('Sáng nay mẹ ăn phở chưa?'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();

      expect(find.text('2 / 2 lời nhắn'), findsOneWidget);
      expect(find.text('Chiều con ghé thăm mẹ nha.'), findsOneWidget);
    });
  });

  group('CaregiverDailyMessageCard & Composer tests', () {
    testWidgets('blocks composer when premium check returns false', (
      tester,
    ) async {
      final api = DailyMessageApi(
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/daily-messages/sent-today') {
            return _jsonResponse({'date': '2026-11-27', 'message': null});
          }
          return _jsonResponse({'message': 'Not found'}, 404);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaregiverDailyMessageCard(
              patientId: '507f1f77bcf86cd799439022',
              patientName: 'Ông Nội',
              api: api,
              premiumChecker: (_) async => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('caregiver-open-daily-message-button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('daily-message-text-field')),
        findsNothing,
      );
    });

    testWidgets(
      'records up to 10s, auto-stops, uploads message, and updates overview card',
      (tester) async {
        var uploadedMultipart = false;
        final fakeRecorder = FakeDailyVoiceRecorder();
        final fakePlayer = FakeDailyVoicePlayer();

        final api = DailyMessageApi(
          client: MockClient((request) async {
            if (request.url.path == '/api/v1/daily-messages/sent-today') {
              return _jsonResponse({'date': '2026-11-27', 'message': null});
            }
            if (request.url.path == '/api/v1/daily-messages' &&
                request.method == 'POST') {
              uploadedMultipart = true;
              return _jsonResponse({
                'id': 'saved-1',
                'patientId': '507f1f77bcf86cd799439022',
                'caregiverId': '507f1f77bcf86cd799439011',
                'caregiverName': 'Con gái Lan',
                'targetDate': '2026-11-27',
                'text': 'Chúc ông buổi sáng vui vẻ!',
                'noteTheme': 'ROSE',
                'hasAudio': true,
                'audioUrl': '/api/v1/daily-messages/saved-1/audio',
                'audioDurationSec': 10,
              });
            }
            return _jsonResponse({'message': 'Not found'}, 404);
          }),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CaregiverDailyMessageCard(
                patientId: '507f1f77bcf86cd799439022',
                patientName: 'Ông Nội',
                api: api,
                premiumChecker: (_) async => true,
                recorderFactory: () => fakeRecorder,
                playerFactory: () => fakePlayer,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('caregiver-open-daily-message-button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hồng ấm'));
        await tester.enterText(
          find.byKey(const Key('daily-message-text-field')),
          'Chúc ông buổi sáng vui vẻ!',
        );

        // Bắt đầu ghi âm và chạy đồng hồ quá 10 giây để kiểm tra tự động ngắt
        await tester.tap(find.byKey(const Key('daily-message-record-button')));
        await tester.pump();
        expect(fakeRecorder.started, isTrue);

        await tester.pump(const Duration(seconds: 10, milliseconds: 200));
        await tester.pumpAndSettle();

        // Đã tự động dừng và hiện nút Nghe thử
        expect(
          find.byKey(const Key('daily-message-preview-button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('daily-message-submit-button')));
        await tester.pumpAndSettle();

        expect(uploadedMultipart, isTrue);
        expect(find.text('Chúc ông buổi sáng vui vẻ!'), findsOneWidget);
        expect(find.text('Sửa thông điệp'), findsOneWidget);
      },
    );
  });

  group('PatientTodayView integration with Sticky Note', () {
    testWidgets('shows Thông điệp hôm nay sticky note on patient home screen', (
      tester,
    ) async {
      final scheduleApi = ScheduleApi(
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/schedule-rules') {
            return _jsonResponse([]);
          }
          return _jsonResponse({'message': 'Not found'}, 404);
        }),
      );
      final dailyMessageApi = DailyMessageApi(
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/daily-messages/today') {
            return _jsonResponse({
              'date': '2026-11-27',
              'messages': [
                {
                  'id': 'patient-home-note-1',
                  'patientId': 'pat-1',
                  'caregiverId': 'cg-1',
                  'caregiverName': 'Con trai Minh',
                  'targetDate': '2026-11-27',
                  'text': 'Bố nhớ uống thuốc sau ăn sáng nha bố!',
                  'noteTheme': 'BUTTER',
                  'hasAudio': false,
                },
              ],
            });
          }
          return _jsonResponse({'message': 'Not found'}, 404);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientTodayView(
              api: scheduleApi,
              dailyMessageApi: dailyMessageApi,
              patientId: 'pat-1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lịch uống hôm nay'), findsOneWidget);
      expect(find.text('Thông điệp hôm nay'), findsOneWidget);
      expect(
        find.text('Bố nhớ uống thuốc sau ăn sáng nha bố!'),
        findsOneWidget,
      );
    });
  });
}
