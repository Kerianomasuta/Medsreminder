import 'dart:async';
import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/alarm_preference.dart';
import '../services/alarm_preference_api.dart';
import '../services/alarm_sound_service.dart';
import '../services/daily_voice_controller.dart';
import '../services/notification_service.dart';
import 'app_components.dart';
import 'glass.dart';

typedef LocalAudioFilePicker = Future<String?> Function();

class AlarmPreferenceCard extends StatefulWidget {
  const AlarmPreferenceCard({
    super.key,
    required this.patientId,
    this.patientName,
    this.isCaregiverView = false,
    this.api,
    this.syncService,
    this.recorderFactory,
    this.playerFactory,
    this.localAudioPicker,
    this.onTestLockAlarm,
  });

  final String patientId;
  final String? patientName;
  final bool isCaregiverView;
  final AlarmPreferenceApi? api;
  final AlarmSoundSyncService? syncService;
  final DailyVoiceRecorder Function()? recorderFactory;
  final DailyVoicePlayer Function()? playerFactory;
  final LocalAudioFilePicker? localAudioPicker;
  final VoidCallback? onTestLockAlarm;

  @override
  State<AlarmPreferenceCard> createState() => _AlarmPreferenceCardState();
}

class _AlarmPreferenceCardState extends State<AlarmPreferenceCard> {
  late final AlarmPreferenceApi _api = widget.api ?? AlarmPreferenceApi();
  late final AlarmSoundSyncService _syncService =
      widget.syncService ?? AlarmSoundSyncService(api: _api);

  AlarmPreference? _preference;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AlarmPreferenceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientId != widget.patientId) {
      _load();
    }
  }

  @override
  void dispose() {
    if (widget.api == null && widget.syncService == null) {
      _api.close();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pref = await _api.getPreference(
        patientId: widget.isCaregiverView ? widget.patientId : null,
      );
      if (!mounted) return;
      setState(() {
        _preference = pref;
        _loading = false;
      });
      if (!widget.isCaregiverView) {
        unawaited(_syncService.applyPreferenceToDevice(pref));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openSheet() async {
    final current =
        _preference ??
        AlarmPreference(
          patientId: widget.patientId,
          mode: AlarmSoundMode.system,
        );

    final updated = await showModalBottomSheet<AlarmPreference>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AlarmPreferenceSheet(
        patientId: widget.patientId,
        patientName: widget.patientName,
        isCaregiverView: widget.isCaregiverView,
        initialPreference: current,
        api: _api,
        syncService: _syncService,
        recorderFactory: widget.recorderFactory,
        playerFactory: widget.playerFactory,
        localAudioPicker: widget.localAudioPicker,
        onTestLockAlarm: widget.onTestLockAlarm,
      ),
    );
    if (updated != null && mounted) {
      setState(() => _preference = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pref = _preference;
    final vipUnlocked = pref?.vipUnlocked == true;

    return Glass(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.music_note_rounded,
                  color: Color(0xFF4F46E5),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Flexible(
                          child: Text(
                            'Chuông báo thức uống thuốc',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1F2A54),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: vipUnlocked
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            vipUnlocked ? 'VIP' : 'Premium',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: vipUnlocked
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _loading
                          ? 'Đang tải cấu hình chuông...'
                          : _error != null
                          ? 'Chưa tải được cấu hình chuông'
                          : pref!.displaySummary +
                              (pref.isFadeInEnabled ? ' · Tăng âm dần 5s' : ''),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF687195),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('open-alarm-preference-button'),
            onPressed: _loading ? null : _openSheet,
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text(
              widget.isCaregiverView
                  ? 'Tùy chỉnh chuông cho ${widget.patientName ?? 'bệnh nhân'}'
                  : 'Chọn chuông báo thức theo sở thích',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AlarmPreferenceSheet extends StatefulWidget {
  const AlarmPreferenceSheet({
    super.key,
    required this.patientId,
    required this.isCaregiverView,
    required this.initialPreference,
    required this.api,
    required this.syncService,
    this.patientName,
    this.recorderFactory,
    this.playerFactory,
    this.localAudioPicker,
    this.onTestLockAlarm,
  });

  final String patientId;
  final String? patientName;
  final bool isCaregiverView;
  final AlarmPreference initialPreference;
  final AlarmPreferenceApi api;
  final AlarmSoundSyncService syncService;
  final DailyVoiceRecorder Function()? recorderFactory;
  final DailyVoicePlayer Function()? playerFactory;
  final LocalAudioFilePicker? localAudioPicker;
  final VoidCallback? onTestLockAlarm;

  @override
  State<AlarmPreferenceSheet> createState() => _AlarmPreferenceSheetState();
}

class _AlarmPreferenceSheetState extends State<AlarmPreferenceSheet> {
  static const int _maxVoiceMillis = 10000;

  late AlarmSoundMode _mode = widget.initialPreference.mode;
  late AlarmPreset _selectedPreset =
      widget.initialPreference.presetId ?? AlarmPreset.gentleChime;
  late bool _fadeIn = widget.initialPreference.isFadeInEnabled;
  late bool _hasExistingVoice = widget.initialPreference.hasVoiceAudio;

  DailyVoicePlayer? _previewPlayer;
  DailyVoiceRecorder? _recorder;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<void>? _completeSub;
  Timer? _recordTimer;

  String? _playingKey;
  String? _importedCustomPath;
  DailyVoiceClip? _recordedClip;
  Uint8List? _cachedRemoteVoice;

  bool _isRecording = false;
  int _recordedMillis = 0;
  bool _saving = false;
  String? _error;

  bool get _vipUnlocked => widget.initialPreference.vipUnlocked;

  bool get _supportsLocalFilePick {
    if (widget.isCaregiverView) return false;
    if (widget.localAudioPicker != null) return true;
    return !kIsWeb && Platform.isAndroid;
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _playSub?.cancel();
    _completeSub?.cancel();
    _previewPlayer?.dispose();
    _recorder?.dispose();
    super.dispose();
  }

  DailyVoicePlayer _ensurePlayer() {
    if (_previewPlayer != null) return _previewPlayer!;
    final player = widget.playerFactory?.call() ?? PluginDailyVoicePlayer();
    _previewPlayer = player;
    _playSub = player.playingStream.listen((playing) {
      if (!mounted) return;
      if (!playing && _playingKey != null) {
        setState(() => _playingKey = null);
      }
    });
    _completeSub = player.completeStream.listen((_) {
      if (!mounted) return;
      setState(() => _playingKey = null);
    });
    return player;
  }

  Future<void> _stopPreview() async {
    await _previewPlayer?.stop();
    if (mounted) setState(() => _playingKey = null);
  }

  Future<void> _previewPreset(AlarmPreset preset) async {
    final key = 'preset:${preset.id}';
    if (_playingKey == key) {
      await _stopPreview();
      return;
    }
    try {
      await _ensurePlayer().playAsset(preset.assetPath);
      if (mounted) setState(() => _playingKey = key);
    } catch (e) {
      if (mounted) setState(() => _error = 'Không phát thử được: $e');
    }
  }

  Future<void> _previewVoice() async {
    const key = 'voice';
    if (_playingKey == key) {
      await _stopPreview();
      return;
    }
    try {
      if (_recordedClip != null) {
        await _ensurePlayer().playBytes(
          _recordedClip!.bytes,
          mimeType: _recordedClip!.mimeType,
        );
      } else {
        final bytes =
            _cachedRemoteVoice ??
            await widget.api.fetchVoiceBytes(
              patientId: widget.isCaregiverView ? widget.patientId : null,
            );
        _cachedRemoteVoice = bytes;
        await _ensurePlayer().playBytes(bytes);
      }
      if (mounted) setState(() => _playingKey = key);
    } catch (e) {
      if (mounted) setState(() => _error = 'Không nghe thử được: $e');
    }
  }

  Future<void> _pickCustomLocalFile() async {
    if (!_checkVipOrShowPrompt()) return;
    setState(() => _error = null);
    try {
      String? pickedPath;
      if (widget.localAudioPicker != null) {
        pickedPath = await widget.localAudioPicker!();
      } else {
        final files = await FilePicker.pickFiles(type: FileType.audio);
        pickedPath = files.isNotEmpty ? files.first.path : null;
      }
      if (pickedPath == null || pickedPath.isEmpty) return;

      final copied = await widget.syncService.importLocalFile(pickedPath);
      if (!mounted) return;
      setState(() {
        _importedCustomPath = copied ?? pickedPath;
        _mode = AlarmSoundMode.customLocal;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Không chọn được file nhạc: $e');
    }
  }

  Future<void> _toggleRecordVoice() async {
    if (!_checkVipOrShowPrompt()) return;
    if (_isRecording) {
      await _stopRecording();
      return;
    }

    await _stopPreview();
    _recorder ??= widget.recorderFactory?.call() ?? PluginDailyVoiceRecorder();
    final allowed = await _recorder!.hasPermission();
    if (!allowed) {
      if (!mounted) return;
      setState(() {
        _error = 'Vui lòng cấp quyền Micro để ghi âm chuông 10 giây.';
      });
      return;
    }

    setState(() {
      _error = null;
      _recordedClip = null;
      _recordedMillis = 0;
      _isRecording = true;
      _mode = AlarmSoundMode.caregiverVoice;
    });

    try {
      await _recorder!.start();
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
        if (!mounted || !_isRecording) {
          t.cancel();
          return;
        }
        final next = _recordedMillis + 100;
        if (next >= _maxVoiceMillis) {
          setState(() => _recordedMillis = _maxVoiceMillis);
          t.cancel();
          unawaited(_stopRecording());
        } else {
          setState(() => _recordedMillis = next);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _error = 'Không thể bắt đầu ghi âm: $e';
      });
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    if (!_isRecording) return;
    final sec = (_recordedMillis / 1000).clamp(0.5, 10.0);
    setState(() => _isRecording = false);
    final clip = await _recorder?.stop(sec);
    if (!mounted) return;
    setState(() {
      _recordedClip = clip;
      if (clip != null) {
        _hasExistingVoice = true;
      } else {
        _error = 'Đoạn ghi âm chưa hợp lệ, vui lòng thử lại.';
      }
    });
  }

  bool _checkVipOrShowPrompt() {
    if (_vipUnlocked) return true;
    if (widget.isCaregiverView) {
      showPremiumRequiredDialog(context);
    } else {
      setState(() {
        _error =
            'Chuông báo thức theo sở thích thuộc gói VIP. Bạn hoặc người chăm sóc cần nâng cấp Premium để mở khóa.';
      });
    }
    return false;
  }

  void _selectMode(AlarmSoundMode target) {
    if (target != AlarmSoundMode.system && !_checkVipOrShowPrompt()) return;
    setState(() {
      _error = null;
      _mode = target;
    });
  }

  Future<void> _save() async {
    if (_saving || _isRecording) return;
    if (_mode != AlarmSoundMode.system && !_checkVipOrShowPrompt()) return;
    if (_fadeIn && !_vipUnlocked) {
      setState(() => _fadeIn = false);
    }
    if (_mode == AlarmSoundMode.caregiverVoice &&
        _recordedClip == null &&
        !_hasExistingVoice) {
      setState(() {
        _error = 'Chưa có đoạn ghi âm giọng nói nào để đặt làm chuông.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await _stopPreview();
      final saved = await widget.api.updatePreference(
        patientId: widget.isCaregiverView ? widget.patientId : null,
        mode: _mode,
        preset: _mode == AlarmSoundMode.preset ? _selectedPreset : null,
        fadeInSec: _vipUnlocked && _fadeIn ? 5 : 0,
        voiceClip: _recordedClip,
      );
      if (!widget.isCaregiverView) {
        await widget.syncService.applyPreferenceToDevice(
          saved,
          customFilePath: _importedCustomPath,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(saved);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã cập nhật chuông báo thức uống thuốc!'),
          backgroundColor: Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  void _testAlarmNow() {
    if (widget.onTestLockAlarm != null) {
      widget.onTestLockAlarm!();
      return;
    }
    NotificationService.instance.showInstantNotification(
      title: 'Thử chuông báo thức',
      body: 'Đang phát thử âm thanh chuông uống thuốc đã chọn.',
      medicineName: 'Kiểm tra chuông uống thuốc',
      dosage: _mode.label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAndroidPatient =
        !widget.isCaregiverView && !kIsWeb && Platform.isAndroid;

    return Material(
      color: const Color(0xFFF6F8FF),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD2D6EC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.isCaregiverView
                      ? 'Chuông báo thức cho ${widget.patientName ?? 'bệnh nhân'}'
                      : 'Chọn chuông báo thức',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1F2A54),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _vipUnlocked
                      ? 'Tất cả chuông êm dịu & giọng nói đã được mở khóa.'
                      : 'Nâng cấp gói Premium để mở kho chuông êm dịu, nhạc cá nhân & giọng nói người thân.',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF687195)),
                ),
                const SizedBox(height: 16),

                // 1. Mặc định hệ thống
                _ModeOptionTile(
                  key: const Key('alarm-mode-system'),
                  title: 'Chuông mặc định của máy',
                  subtitle: 'Sử dụng nhạc chuông báo thức mặc định trên điện thoại',
                  icon: Icons.phone_android_rounded,
                  selected: _mode == AlarmSoundMode.system,
                  locked: false,
                  onTap: () => _selectMode(AlarmSoundMode.system),
                ),
                const SizedBox(height: 10),

                // 2. Kho chuông êm dịu (Preset)
                _ModeOptionTile(
                  key: const Key('alarm-mode-preset'),
                  title: 'Kho chuông êm dịu',
                  subtitle: 'Âm thanh nhẹ nhàng, tránh giật mình cho người lớn tuổi',
                  icon: Icons.library_music_rounded,
                  selected: _mode == AlarmSoundMode.preset,
                  locked: !_vipUnlocked,
                  onTap: () => _selectMode(AlarmSoundMode.preset),
                ),
                if (_mode == AlarmSoundMode.preset) ...[
                  const SizedBox(height: 8),
                  ...AlarmPreset.values.map((preset) {
                    final active = _selectedPreset == preset;
                    final playing = _playingKey == 'preset:${preset.id}';
                    return Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 8),
                      child: InkWell(
                        key: Key('alarm-preset-${preset.id}'),
                        onTap: () => setState(() => _selectedPreset = preset),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? const Color(0xFFEEF2FF)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: active
                                  ? const Color(0xFF4F46E5)
                                  : const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                preset.icon,
                                color: active
                                    ? const Color(0xFF4F46E5)
                                    : const Color(0xFF687195),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      preset.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      preset.subtitle,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF687195),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: Key('preview-preset-${preset.id}'),
                                onPressed: () => _previewPreset(preset),
                                icon: Icon(
                                  playing
                                      ? Icons.stop_circle_rounded
                                      : Icons.play_circle_fill_rounded,
                                  color: const Color(0xFF4F46E5),
                                  size: 30,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 10),

                // 3. Nhạc từ điện thoại (Android Patient)
                if (_supportsLocalFilePick) ...[
                  _ModeOptionTile(
                    key: const Key('alarm-mode-custom-local'),
                    title: 'Chọn bài nhạc từ điện thoại',
                    subtitle: _importedCustomPath != null
                        ? 'Đã nạp file nhạc riêng vào máy'
                        : 'Chọn file MP3 / M4A / WAV yêu thích của bạn',
                    icon: Icons.audio_file_rounded,
                    selected: _mode == AlarmSoundMode.customLocal,
                    locked: !_vipUnlocked,
                    onTap: _pickCustomLocalFile,
                  ),
                  const SizedBox(height: 10),
                ],

                // 4. Giọng nói người thân 10 giây
                _ModeOptionTile(
                  key: const Key('alarm-mode-voice'),
                  title: 'Giọng nói người thân (10 giây)',
                  subtitle: widget.isCaregiverView
                      ? 'Ghi âm giọng bạn để đánh thức người thân lúc uống thuốc'
                      : _hasExistingVoice
                      ? 'Sử dụng lời nhắn giọng nói từ người chăm sóc'
                      : 'Chưa có ghi âm — người chăm sóc có thể thu từ app của họ',
                  icon: Icons.record_voice_over_rounded,
                  selected: _mode == AlarmSoundMode.caregiverVoice,
                  locked: !_vipUnlocked,
                  onTap: () => _selectMode(AlarmSoundMode.caregiverVoice),
                ),
                if (_mode == AlarmSoundMode.caregiverVoice) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (widget.isCaregiverView)
                          FilledButton.icon(
                            key: const Key('alarm-record-voice-button'),
                            onPressed: _toggleRecordVoice,
                            icon: Icon(
                              _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                            ),
                            label: Text(
                              _isRecording
                                  ? 'Dừng (${(_recordedMillis / 1000).ceil()}s / 10s)'
                                  : _hasExistingVoice
                                  ? 'Thu lại chuông 10s'
                                  : 'Ghi âm chuông 10s',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: _isRecording
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF4F46E5),
                            ),
                          ),
                        if (_hasExistingVoice || _recordedClip != null)
                          OutlinedButton.icon(
                            key: const Key('alarm-preview-voice-button'),
                            onPressed: _previewVoice,
                            icon: Icon(
                              _playingKey == 'voice'
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                            label: Text(
                              _playingKey == 'voice' ? 'Dừng' : 'Nghe thử giọng',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // Fade-in toggle
                Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: SwitchListTile.adaptive(
                      key: const Key('alarm-fade-in-switch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Tăng âm lượng từ từ (5 giây)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: const Text(
                        'Âm thanh nhỏ dần lúc đầu, tránh làm người bệnh giật mình',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF687195),
                        ),
                      ),
                      value: _fadeIn,
                      onChanged: (value) {
                        if (value && !_checkVipOrShowPrompt()) return;
                        setState(() => _fadeIn = value);
                      },
                    ),
                  ),
                ),

                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (isAndroidPatient || widget.onTestLockAlarm != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('alarm-test-now-button'),
                          onPressed: _testAlarmNow,
                          icon: const Icon(Icons.notifications_active_rounded, size: 18),
                          label: const Text('Thử chuông'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        key: const Key('alarm-save-preference-button'),
                        onPressed: (_saving || _isRecording) ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(
                          _saving ? 'Đang lưu...' : 'Lưu cài đặt chuông',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF4F46E5),
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeOptionTile extends StatelessWidget {
  const _ModeOptionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFEEF2FF) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? const Color(0xFF4F46E5) : const Color(0xFFE5E7EB),
          width: selected ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: selected ? const Color(0xFF4F46E5) : const Color(0xFF687195),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF687195),
                  ),
                ),
              ],
            ),
          ),
          if (locked)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_rounded, size: 12, color: Color(0xFFB45309)),
                  SizedBox(width: 3),
                  Text(
                    'VIP',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            )
          else if (selected)
            const Icon(Icons.check_circle_rounded, color: Color(0xFF4F46E5)),
        ],
      ),
    ),
  );
}
