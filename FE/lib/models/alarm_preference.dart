import 'package:flutter/material.dart';

enum AlarmSoundMode {
  system,
  preset,
  customLocal,
  caregiverVoice;

  String get apiValue => switch (this) {
    AlarmSoundMode.system => 'SYSTEM',
    AlarmSoundMode.preset => 'PRESET',
    AlarmSoundMode.customLocal => 'CUSTOM_LOCAL',
    AlarmSoundMode.caregiverVoice => 'CAREGIVER_VOICE',
  };

  String get label => switch (this) {
    AlarmSoundMode.system => 'Chuông mặc định của máy',
    AlarmSoundMode.preset => 'Kho chuông êm dịu (VIP)',
    AlarmSoundMode.customLocal => 'Nhạc từ điện thoại (VIP)',
    AlarmSoundMode.caregiverVoice => 'Giọng nói người thân 10s (VIP)',
  };

  static AlarmSoundMode fromApi(String? raw) => switch (raw?.toUpperCase()) {
    'PRESET' => AlarmSoundMode.preset,
    'CUSTOM_LOCAL' => AlarmSoundMode.customLocal,
    'CAREGIVER_VOICE' => AlarmSoundMode.caregiverVoice,
    _ => AlarmSoundMode.system,
  };
}

enum AlarmPreset {
  gentleChime,
  warmPiano,
  morningNature;

  String get id => switch (this) {
    AlarmPreset.gentleChime => 'gentle_chime',
    AlarmPreset.warmPiano => 'warm_piano',
    AlarmPreset.morningNature => 'morning_nature',
  };

  String get assetPath => 'sounds/$id.wav';

  String get title => switch (this) {
    AlarmPreset.gentleChime => 'Chuông gió dịu nhẹ',
    AlarmPreset.warmPiano => 'Giai điệu Piano ấm',
    AlarmPreset.morningNature => 'Ban mai thanh bình',
  };

  String get subtitle => switch (this) {
    AlarmPreset.gentleChime => 'Âm vang nhẹ nhàng, không gây giật mình',
    AlarmPreset.warmPiano => 'Hợp âm ấm áp cho giấc ngủ trưa & sáng sớm',
    AlarmPreset.morningNature => 'Nhịp sáo thư thái, dễ tỉnh táo nhẹ nhàng',
  };

  IconData get icon => switch (this) {
    AlarmPreset.gentleChime => Icons.notifications_active_outlined,
    AlarmPreset.warmPiano => Icons.piano_rounded,
    AlarmPreset.morningNature => Icons.wb_sunny_outlined,
  };

  static AlarmPreset? fromId(String? raw) => switch (raw?.toLowerCase()) {
    'gentle_chime' => AlarmPreset.gentleChime,
    'warm_piano' => AlarmPreset.warmPiano,
    'morning_nature' => AlarmPreset.morningNature,
    _ => null,
  };
}

class AlarmPreference {
  const AlarmPreference({
    required this.patientId,
    required this.mode,
    this.presetId,
    this.fadeInSec = 0,
    this.hasVoiceAudio = false,
    this.voiceUrl,
    this.voiceDurationSec,
    this.voiceUpdatedAt,
    this.vipUnlocked = false,
    this.updatedByName,
    this.updatedByRole,
  });

  final String patientId;
  final AlarmSoundMode mode;
  final AlarmPreset? presetId;
  final int fadeInSec;
  final bool hasVoiceAudio;
  final String? voiceUrl;
  final double? voiceDurationSec;
  final DateTime? voiceUpdatedAt;
  final bool vipUnlocked;
  final String? updatedByName;
  final String? updatedByRole;

  bool get isFadeInEnabled => fadeInSec > 0;

  String get displaySummary => switch (mode) {
    AlarmSoundMode.system => 'Chuông mặc định của điện thoại',
    AlarmSoundMode.preset =>
      presetId != null ? presetId!.title : 'Chuông êm dịu có sẵn',
    AlarmSoundMode.customLocal => 'Bài nhạc yêu thích trên điện thoại',
    AlarmSoundMode.caregiverVoice => hasVoiceAudio
        ? 'Giọng nói người thân (${voiceDurationSec?.toStringAsFixed(0) ?? '10'}s)'
        : 'Giọng nói người thân',
  };

  factory AlarmPreference.fromJson(Map<String, dynamic> json) {
    final rawUpdated = json['voiceUpdatedAt'];
    return AlarmPreference(
      patientId: (json['patientId'] ?? '').toString(),
      mode: AlarmSoundMode.fromApi(json['mode']?.toString()),
      presetId: AlarmPreset.fromId(json['presetId']?.toString()),
      fadeInSec: (json['fadeInSec'] as num?)?.toInt() ?? 0,
      hasVoiceAudio: json['hasVoiceAudio'] == true,
      voiceUrl: json['voiceUrl']?.toString(),
      voiceDurationSec: (json['voiceDurationSec'] as num?)?.toDouble(),
      voiceUpdatedAt:
          rawUpdated == null ? null : DateTime.tryParse(rawUpdated.toString()),
      vipUnlocked: json['vipUnlocked'] == true,
      updatedByName: json['updatedByName']?.toString(),
      updatedByRole: json['updatedByRole']?.toString(),
    );
  }
}
