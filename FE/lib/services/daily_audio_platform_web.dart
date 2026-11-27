import 'dart:typed_data';

import 'package:http/http.dart' as http;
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
  final supportsOpus = await recorder.isEncoderSupported(AudioEncoder.opus);
  final encoder = supportsOpus ? AudioEncoder.opus : AudioEncoder.aacLc;
  final ext = supportsOpus ? 'webm' : 'm4a';
  final mime = supportsOpus ? 'audio/webm' : 'audio/mp4';

  return PreparedRecordingTarget(
    path: '',
    config: RecordConfig(
      encoder: encoder,
      bitRate: 48000,
      sampleRate: 22050,
      numChannels: 1,
    ),
    mimeType: mime,
    filename: 'daily_msg_${DateTime.now().millisecondsSinceEpoch}.$ext',
  );
}

Future<Uint8List> readRecordedAudioBytes(String blobUrl) async {
  final response = await http.get(Uri.parse(blobUrl));
  if (response.statusCode >= 200 && response.statusCode < 300) {
    return response.bodyBytes;
  }
  throw Exception('Không thể đọc dữ liệu ghi âm từ trình duyệt.');
}
