import 'dart:async';

import 'package:flutter/material.dart';

import '../models/daily_message.dart';
import '../services/daily_message_api.dart';
import '../services/daily_voice_controller.dart';
import 'app_components.dart';
import 'glass.dart';

typedef PremiumAccessChecker = Future<bool> Function(BuildContext context);

class CaregiverDailyMessageCard extends StatefulWidget {
  const CaregiverDailyMessageCard({
    super.key,
    required this.patientId,
    required this.patientName,
    this.api,
    this.premiumChecker,
    this.recorderFactory,
    this.playerFactory,
  });

  final String patientId;
  final String patientName;
  final DailyMessageApi? api;
  final PremiumAccessChecker? premiumChecker;
  final DailyVoiceRecorder Function()? recorderFactory;
  final DailyVoicePlayer Function()? playerFactory;

  @override
  State<CaregiverDailyMessageCard> createState() =>
      _CaregiverDailyMessageCardState();
}

class _CaregiverDailyMessageCardState extends State<CaregiverDailyMessageCard> {
  late final DailyMessageApi _api = widget.api ?? DailyMessageApi();
  DailyMessage? _sentMessage;
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CaregiverDailyMessageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientId != widget.patientId) {
      _load();
    }
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final msg = await _api.getSentTodayForCaregiver(widget.patientId);
      if (!mounted) return;
      setState(() {
        _sentMessage = msg;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _openComposer() async {
    final checker = widget.premiumChecker ?? requirePremiumAccess;
    if (!await checker(context) || !mounted) return;

    final saved = await showModalBottomSheet<DailyMessage>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DailyMessageComposerSheet(
        patientId: widget.patientId,
        patientName: widget.patientName,
        existingMessage: _sentMessage,
        api: _api,
        recorderFactory: widget.recorderFactory,
        playerFactory: widget.playerFactory,
      ),
    );
    if (saved != null && mounted) {
      setState(() => _sentMessage = saved);
    }
  }

  Future<void> _confirmDelete() async {
    final msg = _sentMessage;
    if (msg == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gỡ thông điệp hôm nay?'),
        content: Text(
          'Tờ ghi chú hôm nay gửi cho ${widget.patientName} sẽ bị xóa khỏi trang chủ của người thân.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Xóa thông điệp'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.deleteMessage(msg.id);
      if (!mounted) return;
      setState(() => _sentMessage = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xóa thông điệp hôm nay.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không xóa được thông điệp: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = _sentMessage;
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
                  color: const Color(0xFFFFF3C4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF3DA7E)),
                ),
                child: const Icon(
                  Icons.sticky_note_2_rounded,
                  color: Color(0xFF9A6700),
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
                            'Thông điệp hôm nay',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1F2A54),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'VIP',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _loading
                          ? 'Đang kiểm tra trạng thái...'
                          : msg != null
                          ? _statusSummary(msg)
                          : _loadError != null
                          ? 'Chưa tải được trạng thái thông điệp'
                          : 'Gửi sticky note hoặc ghi âm 10s cho ${widget.patientName}',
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
          if (msg != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: msg.noteTheme.paperTop,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: msg.noteTheme.paperBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (msg.hasText)
                    Text(
                      msg.text!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2A2118),
                        height: 1.4,
                      ),
                    ),
                  if (msg.hasAudio) ...[
                    if (msg.hasText) const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.graphic_eq_rounded,
                          size: 16,
                          color: msg.noteTheme.accentColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Đoạn ghi âm ${msg.audioDurationSec?.toStringAsFixed(0) ?? '10'} giây',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: msg.noteTheme.accentColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('caregiver-open-daily-message-button'),
                  onPressed: _loading ? null : _openComposer,
                  icon: Icon(
                    msg != null ? Icons.edit_note_rounded : Icons.mic_none_rounded,
                    size: 19,
                  ),
                  label: Text(msg != null ? 'Sửa thông điệp' : 'Gửi thông điệp'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4F46E5),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              if (msg != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('caregiver-delete-daily-message-button'),
                  onPressed: _confirmDelete,
                  tooltip: 'Gỡ thông điệp hôm nay',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _statusSummary(DailyMessage msg) {
    if (msg.isHearted) return 'Người thân đã xem và thả tim ❤️';
    if (msg.isAcknowledged) return 'Người thân đã đọc / nghe hôm nay';
    return 'Đã dán lên trang chủ · Chờ người thân mở xem';
  }
}

class DailyMessageComposerSheet extends StatefulWidget {
  const DailyMessageComposerSheet({
    super.key,
    required this.patientId,
    required this.patientName,
    required this.api,
    this.existingMessage,
    this.recorderFactory,
    this.playerFactory,
  });

  final String patientId;
  final String patientName;
  final DailyMessageApi api;
  final DailyMessage? existingMessage;
  final DailyVoiceRecorder Function()? recorderFactory;
  final DailyVoicePlayer Function()? playerFactory;

  @override
  State<DailyMessageComposerSheet> createState() =>
      _DailyMessageComposerSheetState();
}

class _DailyMessageComposerSheetState extends State<DailyMessageComposerSheet> {
  static const int _maxRecordingMillis = 10000;
  static const int _maxTextLength = 240;

  late final TextEditingController _textController = TextEditingController(
    text: widget.existingMessage?.text ?? '',
  );
  late DailyNoteTheme _selectedTheme =
      widget.existingMessage?.noteTheme ?? DailyNoteTheme.butter;
  late bool _keepExistingAudio = widget.existingMessage?.hasAudio == true;

  DailyVoiceRecorder? _recorder;
  DailyVoicePlayer? _previewPlayer;
  StreamSubscription<double>? _ampSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<void>? _completeSub;
  Timer? _recordTicker;

  bool _isRecording = false;
  bool _isPreviewPlaying = false;
  bool _submitting = false;
  int _recordedMillis = 0;
  double _liveAmplitude = 0.2;
  DailyVoiceClip? _recordedClip;
  String? _error;

  @override
  void initState() {
    super.initState();
    _textController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    _ampSub?.cancel();
    _playSub?.cancel();
    _completeSub?.cancel();
    _recorder?.dispose();
    _previewPlayer?.dispose();
    _textController.dispose();
    super.dispose();
  }

  DailyVoiceRecorder _ensureRecorder() {
    if (_recorder != null) return _recorder!;
    final rec = widget.recorderFactory?.call() ?? PluginDailyVoiceRecorder();
    _recorder = rec;
    _ampSub = rec.amplitudeStream.listen((amp) {
      if (!mounted) return;
      setState(() => _liveAmplitude = amp);
    });
    return rec;
  }

  DailyVoicePlayer _ensurePreviewPlayer() {
    if (_previewPlayer != null) return _previewPlayer!;
    final player = widget.playerFactory?.call() ?? PluginDailyVoicePlayer();
    _previewPlayer = player;
    _playSub = player.playingStream.listen((playing) {
      if (!mounted) return;
      setState(() => _isPreviewPlaying = playing);
    });
    _completeSub = player.completeStream.listen((_) {
      if (!mounted) return;
      setState(() => _isPreviewPlaying = false);
    });
    return player;
  }

  Future<void> _toggleRecording() async {
    if (_submitting) return;
    if (_isRecording) {
      await _stopRecording();
      return;
    }

    if (_isPreviewPlaying) {
      await _previewPlayer?.stop();
    }

    final recorder = _ensureRecorder();
    final allowed = await recorder.hasPermission();
    if (!allowed) {
      if (!mounted) return;
      setState(() {
        _error = 'Vui lòng cấp quyền Micro để ghi âm lời nhắn 10 giây.';
      });
      return;
    }

    setState(() {
      _error = null;
      _recordedClip = null;
      _keepExistingAudio = false;
      _recordedMillis = 0;
      _isRecording = true;
    });

    try {
      await recorder.start();
      _recordTicker?.cancel();
      _recordTicker = Timer.periodic(const Duration(milliseconds: 100), (timer) {
        if (!mounted || !_isRecording) {
          timer.cancel();
          return;
        }
        final next = _recordedMillis + 100;
        if (next >= _maxRecordingMillis) {
          setState(() => _recordedMillis = _maxRecordingMillis);
          timer.cancel();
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
    _recordTicker?.cancel();
    _recordTicker = null;
    if (!_isRecording) return;

    final elapsedSec = (_recordedMillis / 1000).clamp(0.5, 10.0);
    setState(() => _isRecording = false);
    try {
      final clip = await _ensureRecorder().stop(elapsedSec);
      if (!mounted) return;
      setState(() {
        _recordedClip = clip;
        if (clip == null) {
          _error = 'Đoạn ghi âm quá ngắn hoặc không thu được âm thanh.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Lỗi lưu đoạn ghi âm: $e');
    }
  }

  Future<void> _togglePreview() async {
    final clip = _recordedClip;
    if (clip == null) return;
    final player = _ensurePreviewPlayer();
    if (_isPreviewPlaying) {
      await player.pause();
    } else {
      await player.playBytes(clip.bytes, mimeType: clip.mimeType);
    }
  }

  void _clearAudio() {
    if (_isPreviewPlaying) {
      _previewPlayer?.stop();
    }
    setState(() {
      _recordedClip = null;
      _keepExistingAudio = false;
      _recordedMillis = 0;
    });
  }

  bool get _hasContent {
    final hasText = _textController.text.trim().isNotEmpty;
    final hasAudio = _recordedClip != null || _keepExistingAudio;
    return hasText || hasAudio;
  }

  Future<void> _submit() async {
    if (!_hasContent || _isRecording || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final saved = await widget.api.upsertToday(
        patientId: widget.patientId,
        text: _textController.text.trim(),
        noteTheme: _selectedTheme,
        voiceClip: _recordedClip,
        clearAudio: widget.existingMessage?.hasAudio == true &&
            !_keepExistingAudio &&
            _recordedClip == null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã gửi thông điệp hôm nay lên trang chủ người thân!'),
          backgroundColor: Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final recordProgress = (_recordedMillis / _maxRecordingMillis).clamp(0.0, 1.0);
    final recordedSecText =
        '00:${(_recordedMillis / 1000).ceil().clamp(0, 10).toString().padLeft(2, '0')}';

    return Material(
      color: const Color(0xFFF7F8FD),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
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
                  'Thông điệp hôm nay cho ${widget.patientName}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1F2A54),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Dán tờ sticky note viết tay, ghi âm tối đa 10 giây, hoặc cả hai.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF687195)),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Màu giấy ghi chú',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: DailyNoteTheme.values.map((theme) {
                    final selected = theme == _selectedTheme;
                    return InkWell(
                      onTap: () => setState(() => _selectedTheme = theme),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.paperTop,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? theme.accentColor
                                : theme.paperBorder,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: theme.paperBottom,
                                shape: BoxShape.circle,
                                border: Border.all(color: theme.accentColor),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              theme.label,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF2A2118),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_selectedTheme.paperTop, _selectedTheme.paperBottom],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _selectedTheme.paperBorder),
                  ),
                  child: TextField(
                    key: const Key('daily-message-text-field'),
                    controller: _textController,
                    maxLines: 4,
                    minLines: 3,
                    maxLength: _maxTextLength,
                    style: const TextStyle(
                      fontFamily: 'serif',
                      fontSize: 16.5,
                      height: 1.4,
                      color: Color(0xFF2A2118),
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText:
                          'Ví dụ: Bố nhớ ăn sáng kỹ rồi uống viên huyết áp nha bố...',
                      hintStyle: TextStyle(
                        fontFamily: 'Arial',
                        fontSize: 14.5,
                        color: Color(0xFF8B7A62),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Lời nhắn thoại (tối đa 10 giây)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1F2A54),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isRecording
                                ? '$recordedSecText / 00:10'
                                : _recordedClip != null
                                ? '${_recordedClip!.durationSec.toStringAsFixed(1)}s'
                                : _keepExistingAudio
                                ? '${widget.existingMessage?.audioDurationSec?.toStringAsFixed(1) ?? '10'}s (đang giữ)'
                                : '00:00 / 00:10',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: _isRecording
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF4F46E5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_recordedClip == null && !_keepExistingAudio)
                        Row(
                          children: [
                            InkWell(
                              key: const Key('daily-message-record-button'),
                              onTap: _toggleRecording,
                              customBorder: const CircleBorder(),
                              child: SizedBox(
                                width: 64,
                                height: 64,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox(
                                      width: 64,
                                      height: 64,
                                      child: CircularProgressIndicator(
                                        value: _isRecording ? recordProgress : 0,
                                        strokeWidth: 4,
                                        backgroundColor: const Color(0xFFE5E7EB),
                                        color: const Color(0xFFDC2626),
                                      ),
                                    ),
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 140),
                                      width: _isRecording
                                          ? 42 + (_liveAmplitude * 10)
                                          : 52,
                                      height: _isRecording
                                          ? 42 + (_liveAmplitude * 10)
                                          : 52,
                                      decoration: BoxDecoration(
                                        color: _isRecording
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFF4F46E5),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        _isRecording
                                            ? Icons.stop_rounded
                                            : Icons.mic_rounded,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                _isRecording
                                    ? 'Đang ghi âm... Hệ thống sẽ tự dừng sau 10 giây hoặc chạm lại để dừng sớm.'
                                    : 'Chạm vào nút micro để bắt đầu ghi âm lời nhắn giọng nói (tối đa 10 giây).',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF5D678B),
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (_recordedClip != null)
                                OutlinedButton.icon(
                                  key: const Key('daily-message-preview-button'),
                                  onPressed: _togglePreview,
                                  icon: Icon(
                                    _isPreviewPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                  label: Text(
                                    _isPreviewPlaying ? 'Tạm dừng' : 'Nghe thử',
                                  ),
                                )
                              else
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF16A34A),
                                      size: 20,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Đang giữ đoạn ghi âm cũ',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              TextButton.icon(
                                key: const Key('daily-message-clear-audio-button'),
                                onPressed: _clearAudio,
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  color: Color(0xFFDC2626),
                                  size: 18,
                                ),
                                label: const Text(
                                  'Thu lại / Xóa',
                                  style: TextStyle(color: Color(0xFFDC2626)),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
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
                FilledButton.icon(
                  key: const Key('daily-message-submit-button'),
                  onPressed: (_hasContent && !_isRecording && !_submitting)
                      ? _submit
                      : null,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    _submitting
                        ? 'Đang gửi thông điệp...'
                        : 'Gửi thông điệp hôm nay',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4F46E5),
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
