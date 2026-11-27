import 'package:flutter/material.dart';

enum DailyNoteTheme {
  butter,
  rose,
  mint;

  String get apiValue => switch (this) {
    DailyNoteTheme.butter => 'BUTTER',
    DailyNoteTheme.rose => 'ROSE',
    DailyNoteTheme.mint => 'MINT',
  };

  String get label => switch (this) {
    DailyNoteTheme.butter => 'Vàng bơ',
    DailyNoteTheme.rose => 'Hồng ấm',
    DailyNoteTheme.mint => 'Bạc hà',
  };

  Color get paperTop => switch (this) {
    DailyNoteTheme.butter => const Color(0xFFFFF8D6),
    DailyNoteTheme.rose => const Color(0xFFFFEEF1),
    DailyNoteTheme.mint => const Color(0xFFEAF9F3),
  };

  Color get paperBottom => switch (this) {
    DailyNoteTheme.butter => const Color(0xFFFFECA8),
    DailyNoteTheme.rose => const Color(0xFFFFDCE3),
    DailyNoteTheme.mint => const Color(0xFFD1F2E5),
  };

  Color get tapeColor => switch (this) {
    DailyNoteTheme.butter => const Color(0xFFE9D48A),
    DailyNoteTheme.rose => const Color(0xFFF3BAC6),
    DailyNoteTheme.mint => const Color(0xFFA7DFC9),
  };

  Color get paperBorder => switch (this) {
    DailyNoteTheme.butter => const Color(0xFFF3DA7E),
    DailyNoteTheme.rose => const Color(0xFFF6C2CE),
    DailyNoteTheme.mint => const Color(0xFFAFE4D0),
  };

  Color get accentColor => switch (this) {
    DailyNoteTheme.butter => const Color(0xFF4F46E5),
    DailyNoteTheme.rose => const Color(0xFFBE123C),
    DailyNoteTheme.mint => const Color(0xFF0F766E),
  };

  static DailyNoteTheme fromApi(String? raw) => switch (raw?.toUpperCase()) {
    'ROSE' => DailyNoteTheme.rose,
    'MINT' => DailyNoteTheme.mint,
    _ => DailyNoteTheme.butter,
  };
}

class DailyMessage {
  const DailyMessage({
    required this.id,
    required this.patientId,
    required this.caregiverId,
    required this.caregiverName,
    required this.targetDate,
    this.text,
    this.noteTheme = DailyNoteTheme.butter,
    this.hasAudio = false,
    this.audioUrl,
    this.audioDurationSec,
    this.acknowledgedAt,
    this.heartedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String patientId;
  final String caregiverId;
  final String caregiverName;
  final String targetDate;
  final String? text;
  final DailyNoteTheme noteTheme;
  final bool hasAudio;
  final String? audioUrl;
  final double? audioDurationSec;
  final DateTime? acknowledgedAt;
  final DateTime? heartedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAcknowledged => acknowledgedAt != null;
  bool get isHearted => heartedAt != null;
  bool get hasText => text != null && text!.trim().isNotEmpty;

  factory DailyMessage.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic value) =>
        value == null ? null : DateTime.tryParse(value.toString());

    return DailyMessage(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      caregiverId: (json['caregiverId'] ?? '').toString(),
      caregiverName: (json['caregiverName'] ?? 'Người thân').toString(),
      targetDate: (json['targetDate'] ?? '').toString(),
      text: json['text']?.toString(),
      noteTheme: DailyNoteTheme.fromApi(json['noteTheme']?.toString()),
      hasAudio: json['hasAudio'] == true,
      audioUrl: json['audioUrl']?.toString(),
      audioDurationSec: (json['audioDurationSec'] as num?)?.toDouble(),
      acknowledgedAt: parseDate(json['acknowledgedAt']),
      heartedAt: parseDate(json['heartedAt']),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
    );
  }
}
