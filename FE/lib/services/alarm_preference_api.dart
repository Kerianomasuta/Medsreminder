import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/alarm_preference.dart';
import 'api_base_url.dart';
import 'daily_voice_controller.dart';
import 'http_client_factory.dart';

class AlarmPreferenceApiException implements Exception {
  const AlarmPreferenceApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class AlarmPreferenceApi {
  AlarmPreferenceApi({http.Client? client})
    : _client = client ?? createHttpClient();

  final http.Client _client;

  void close() => _client.close();

  Future<AlarmPreference> getPreference({String? patientId}) async {
    final query = patientId != null && patientId.isNotEmpty
        ? '?patientId=${Uri.encodeQueryComponent(patientId)}'
        : '';
    final uri = Uri.parse('$apiBaseUrl/api/v1/alarm-preferences$query');
    late http.Response response;
    try {
      response = await _client.get(
        uri,
        headers: const {'Accept': 'application/json'},
      );
    } catch (_) {
      throw const AlarmPreferenceApiException(
        0,
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return AlarmPreference.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw AlarmPreferenceApiException(
      response.statusCode,
      _extractError(response.body, 'Không tải được cấu hình chuông báo thức'),
    );
  }

  Future<AlarmPreference> updatePreference({
    String? patientId,
    required AlarmSoundMode mode,
    AlarmPreset? preset,
    int fadeInSec = 5,
    DailyVoiceClip? voiceClip,
    bool clearVoice = false,
  }) async {
    final uri = Uri.parse('$apiBaseUrl/api/v1/alarm-preferences');
    late http.Response response;
    try {
      if (voiceClip != null) {
        final request = http.MultipartRequest('PUT', uri)
          ..headers['Accept'] = 'application/json'
          ..fields['mode'] = mode.apiValue
          ..fields['fadeInSec'] = fadeInSec.toString()
          ..fields['voiceDurationSec'] = voiceClip.durationSec.toString()
          ..fields['clearVoice'] = clearVoice.toString();
        if (patientId != null && patientId.isNotEmpty) {
          request.fields['patientId'] = patientId;
        }
        if (preset != null) {
          request.fields['presetId'] = preset.id;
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
          'mode': mode.apiValue,
          'fadeInSec': fadeInSec,
          'clearVoice': clearVoice,
        };
        if (patientId != null && patientId.isNotEmpty) {
          body['patientId'] = patientId;
        }
        if (preset != null) {
          body['presetId'] = preset.id;
        }
        response = await _client.put(
          uri,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode(body),
        );
      }
    } catch (_) {
      throw const AlarmPreferenceApiException(
        0,
        'Không thể lưu cấu hình chuông. Vui lòng thử lại.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return AlarmPreference.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw AlarmPreferenceApiException(
      response.statusCode,
      _extractError(response.body, 'Không thể lưu cấu hình chuông báo thức'),
    );
  }

  Future<Uint8List> fetchVoiceBytes({String? patientId}) async {
    final query = patientId != null && patientId.isNotEmpty
        ? '?patientId=${Uri.encodeQueryComponent(patientId)}'
        : '';
    final uri = Uri.parse('$apiBaseUrl/api/v1/alarm-preferences/voice$query');
    late http.Response response;
    try {
      response = await _client.get(uri, headers: const {'Accept': 'audio/*'});
    } catch (_) {
      throw const AlarmPreferenceApiException(
        0,
        'Không tải được âm thanh giọng nói chuông báo thức.',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw AlarmPreferenceApiException(
      response.statusCode,
      _extractError(response.body, 'Không tải được âm thanh giọng nói'),
    );
  }

  String _extractError(String body, String fallback) {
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
