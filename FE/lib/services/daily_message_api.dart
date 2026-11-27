import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/daily_message.dart';
import 'api_base_url.dart';
import 'daily_voice_controller.dart';
import 'http_client_factory.dart';

class DailyMessageApiException implements Exception {
  const DailyMessageApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class DailyMessageApi {
  DailyMessageApi({http.Client? client})
    : _client = client ?? createHttpClient();

  final http.Client _client;

  void close() => _client.close();

  Future<List<DailyMessage>> getTodayForPatient({String? patientId}) async {
    final query = patientId != null && patientId.isNotEmpty
        ? '?patientId=${Uri.encodeQueryComponent(patientId)}'
        : '';
    final uri = Uri.parse('$apiBaseUrl/api/v1/daily-messages/today$query');
    final response = await _sendGet(uri);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final list = json['messages'] as List<dynamic>? ?? const [];
    return list
        .map((e) => DailyMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<DailyMessage?> getSentTodayForCaregiver(String patientId) async {
    final uri = Uri.parse(
      '$apiBaseUrl/api/v1/daily-messages/sent-today?patientId=${Uri.encodeQueryComponent(patientId)}',
    );
    final response = await _sendGet(uri);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final raw = json['message'];
    if (raw is Map<String, dynamic>) {
      return DailyMessage.fromJson(raw);
    }
    return null;
  }

  Future<DailyMessage> upsertToday({
    required String patientId,
    String? text,
    DailyNoteTheme noteTheme = DailyNoteTheme.butter,
    DailyVoiceClip? voiceClip,
    bool clearAudio = false,
  }) async {
    final uri = Uri.parse('$apiBaseUrl/api/v1/daily-messages');

    late http.Response response;
    try {
      if (voiceClip != null) {
        final request = http.MultipartRequest('POST', uri)
          ..headers['Accept'] = 'application/json'
          ..fields['patientId'] = patientId
          ..fields['noteTheme'] = noteTheme.apiValue
          ..fields['audioDurationSec'] = voiceClip.durationSec.toString()
          ..fields['clearAudio'] = clearAudio.toString();
        if (text != null && text.trim().isNotEmpty) {
          request.fields['text'] = text.trim();
        }
        request.files.add(
          http.MultipartFile.fromBytes(
            'audio',
            voiceClip.bytes,
            filename: voiceClip.filename,
          ),
        );
        final streamed = await _client.send(request);
        response = await http.Response.fromStream(streamed);
      } else {
        final body = <String, dynamic>{
          'patientId': patientId,
          'noteTheme': noteTheme.apiValue,
          'clearAudio': clearAudio,
        };
        if (text != null && text.trim().isNotEmpty) {
          body['text'] = text.trim();
        }
        response = await _client.post(
          uri,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode(body),
        );
      }
    } catch (_) {
      throw const DailyMessageApiException(
        0,
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return DailyMessage.fromJson(decoded);
    }

    throw DailyMessageApiException(
      response.statusCode,
      _extractErrorMessage(response.body, 'Không thể gửi thông điệp hôm nay'),
    );
  }

  Future<Uint8List> fetchAudioBytes(String messageId) async {
    final uri = Uri.parse(
      '$apiBaseUrl/api/v1/daily-messages/${Uri.encodeComponent(messageId)}/audio',
    );
    late http.Response response;
    try {
      response = await _client.get(uri, headers: const {'Accept': 'audio/*'});
    } catch (_) {
      throw const DailyMessageApiException(
        0,
        'Không thể tải đoạn ghi âm. Vui lòng thử lại.',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw DailyMessageApiException(
      response.statusCode,
      _extractErrorMessage(response.body, 'Không thể tải đoạn ghi âm'),
    );
  }

  Future<DailyMessage> react(
    String messageId, {
    bool acknowledge = true,
    bool? heart,
  }) async {
    final uri = Uri.parse(
      '$apiBaseUrl/api/v1/daily-messages/${Uri.encodeComponent(messageId)}/react',
    );
    final payload = <String, dynamic>{'acknowledge': acknowledge};
    if (heart != null) payload['heart'] = heart;

    late http.Response response;
    try {
      response = await _client.patch(
        uri,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(payload),
      );
    } catch (_) {
      throw const DailyMessageApiException(
        0,
        'Không thể gửi phản hồi. Vui lòng thử lại.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return DailyMessage.fromJson(decoded);
    }
    throw DailyMessageApiException(
      response.statusCode,
      _extractErrorMessage(response.body, 'Không thể gửi phản hồi'),
    );
  }

  Future<void> deleteMessage(String messageId) async {
    final uri = Uri.parse(
      '$apiBaseUrl/api/v1/daily-messages/${Uri.encodeComponent(messageId)}',
    );
    late http.Response response;
    try {
      response = await _client.delete(
        uri,
        headers: const {'Accept': 'application/json'},
      );
    } catch (_) {
      throw const DailyMessageApiException(
        0,
        'Không thể xóa thông điệp. Vui lòng thử lại.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DailyMessageApiException(
        response.statusCode,
        _extractErrorMessage(response.body, 'Không thể xóa thông điệp'),
      );
    }
  }

  Future<http.Response> _sendGet(Uri uri) async {
    late http.Response response;
    try {
      response = await _client.get(
        uri,
        headers: const {'Accept': 'application/json'},
      );
    } catch (_) {
      throw const DailyMessageApiException(
        0,
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    throw DailyMessageApiException(
      response.statusCode,
      _extractErrorMessage(response.body, 'Lỗi tải thông điệp hôm nay'),
    );
  }

  String _extractErrorMessage(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['message'] ?? decoded['error'];
        if (msg is List && msg.isNotEmpty) return msg.first.toString();
        if (msg != null && msg.toString().trim().isNotEmpty) {
          return msg.toString();
        }
      }
    } catch (_) {}
    return fallback;
  }
}
