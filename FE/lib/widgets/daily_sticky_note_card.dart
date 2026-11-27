import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/daily_message.dart';
import '../services/daily_message_api.dart';
import '../services/daily_voice_controller.dart';

class DailyStickyNoteSection extends StatefulWidget {
  const DailyStickyNoteSection({
    super.key,
    required this.messages,
    required this.api,
    this.playerFactory,
    this.onMessageUpdated,
  });

  final List<DailyMessage> messages;
  final DailyMessageApi api;
  final DailyVoicePlayer Function()? playerFactory;
  final ValueChanged<DailyMessage>? onMessageUpdated;

  @override
  State<DailyStickyNoteSection> createState() => _DailyStickyNoteSectionState();
}

class _DailyStickyNoteSectionState extends State<DailyStickyNoteSection> {
  int _currentIndex = 0;

  @override
  void didUpdateWidget(covariant DailyStickyNoteSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_currentIndex >= widget.messages.length && widget.messages.isNotEmpty) {
      _currentIndex = 0;
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= widget.messages.length) return;
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.messages.isEmpty) return const SizedBox.shrink();

    if (widget.messages.length == 1) {
      return DailyStickyNoteCard(
        key: ValueKey('daily-note-${widget.messages.first.id}'),
        message: widget.messages.first,
        api: widget.api,
        playerFactory: widget.playerFactory,
        onMessageUpdated: widget.onMessageUpdated,
      );
    }

    final current = widget.messages[_currentIndex];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                '${_currentIndex + 1} / ${widget.messages.length} lời nhắn',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF5D678B),
                ),
              ),
              const SizedBox(width: 8),
              _PagerIconButton(
                icon: Icons.chevron_left_rounded,
                enabled: _currentIndex > 0,
                onTap: () => _goToPage(_currentIndex - 1),
              ),
              const SizedBox(width: 4),
              _PagerIconButton(
                icon: Icons.chevron_right_rounded,
                enabled: _currentIndex < widget.messages.length - 1,
                onTap: () => _goToPage(_currentIndex + 1),
              ),
            ],
          ),
        ),
        GestureDetector(
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v < -250) {
              _goToPage(_currentIndex + 1);
            } else if (v > 250) {
              _goToPage(_currentIndex - 1);
            }
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            child: DailyStickyNoteCard(
              key: ValueKey('daily-note-${current.id}'),
              message: current,
              api: widget.api,
              playerFactory: widget.playerFactory,
              onMessageUpdated: widget.onMessageUpdated,
            ),
          ),
        ),
      ],
    );
  }
}

class _PagerIconButton extends StatelessWidget {
  const _PagerIconButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: enabled ? onTap : null,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: enabled ? 0.8 : 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDDE3FA)),
      ),
      child: Icon(
        icon,
        size: 20,
        color: enabled ? const Color(0xFF2A3256) : const Color(0xFFA0A9C6),
      ),
    ),
  );
}

class DailyStickyNoteCard extends StatefulWidget {
  const DailyStickyNoteCard({
    super.key,
    required this.message,
    required this.api,
    this.playerFactory,
    this.onMessageUpdated,
  });

  final DailyMessage message;
  final DailyMessageApi api;
  final DailyVoicePlayer Function()? playerFactory;
  final ValueChanged<DailyMessage>? onMessageUpdated;

  @override
  State<DailyStickyNoteCard> createState() => _DailyStickyNoteCardState();
}

class _DailyStickyNoteCardState extends State<DailyStickyNoteCard> {
  static const _inkCharcoal = Color(0xFF2A2118);
  static const _inkMuted = Color(0xFF6B5B45);
  static const _heartRose = Color(0xFFE11D48);
  static const _waveBars = <double>[
    0.35, 0.72, 0.48, 0.92, 0.62, 0.40, 0.85, 0.55, 0.96, 0.68,
    0.45, 0.82, 0.52, 0.78, 0.38, 0.88, 0.60, 0.74, 0.44, 0.58,
  ];

  late DailyMessage _message = widget.message;
  DailyVoicePlayer? _player;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  Uint8List? _cachedAudioBytes;
  bool _loadingAudio = false;
  bool _isPlaying = false;
  bool _hasPlayedOnce = false;
  bool _reacting = false;
  String? _audioError;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    final sec = _message.audioDurationSec ?? 0;
    if (sec > 0) {
      _duration = Duration(milliseconds: (sec * 1000).round());
    }
  }

  @override
  void didUpdateWidget(covariant DailyStickyNoteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id ||
        oldWidget.message.updatedAt != widget.message.updatedAt ||
        oldWidget.message.heartedAt != widget.message.heartedAt ||
        oldWidget.message.acknowledgedAt != widget.message.acknowledgedAt) {
      if (oldWidget.message.updatedAt != widget.message.updatedAt) {
        _cachedAudioBytes = null;
        _hasPlayedOnce = false;
        _position = Duration.zero;
      }
      _message = widget.message;
      final sec = _message.audioDurationSec ?? 0;
      if (sec > 0) {
        _duration = Duration(milliseconds: (sec * 1000).round());
      }
    }
  }

  @override
  void dispose() {
    _playingSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _completeSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  DailyVoicePlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final player =
        widget.playerFactory?.call() ?? PluginDailyVoicePlayer();
    _player = player;
    _playingSub = player.playingStream.listen((playing) {
      if (!mounted) return;
      setState(() => _isPlaying = playing);
    });
    _positionSub = player.positionStream.listen((pos) {
      if (!mounted) return;
      setState(() => _position = pos);
    });
    _durationSub = player.durationStream.listen((dur) {
      if (!mounted || dur <= Duration.zero) return;
      setState(() => _duration = dur);
    });
    _completeSub = player.completeStream.listen((_) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _position = Duration.zero;
      });
    });
    return player;
  }

  Future<void> _toggleAudio() async {
    if (_loadingAudio) return;
    final player = _ensurePlayer();

    if (_isPlaying) {
      await player.pause();
      return;
    }

    if (_hasPlayedOnce &&
        _cachedAudioBytes != null &&
        _position > Duration.zero &&
        _position < _duration) {
      await player.resume();
      return;
    }

    setState(() {
      _loadingAudio = _cachedAudioBytes == null;
      _audioError = null;
    });

    try {
      final bytes =
          _cachedAudioBytes ?? await widget.api.fetchAudioBytes(_message.id);
      if (!mounted) return;
      _cachedAudioBytes = bytes;
      setState(() {
        _loadingAudio = false;
        _hasPlayedOnce = true;
      });
      await player.playBytes(bytes);
      if (!_message.isAcknowledged) {
        unawaited(_acknowledgeSilently());
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingAudio = false;
        _audioError = error.toString();
      });
    }
  }

  Future<void> _acknowledgeSilently() async {
    try {
      final updated = await widget.api.react(_message.id, acknowledge: true);
      if (!mounted) return;
      setState(() => _message = updated);
      widget.onMessageUpdated?.call(updated);
    } catch (_) {}
  }

  Future<void> _toggleHeart() async {
    if (_reacting) return;
    setState(() => _reacting = true);
    final nextHeart = !_message.isHearted;
    try {
      final updated = await widget.api.react(
        _message.id,
        acknowledge: true,
        heart: nextHeart,
      );
      if (!mounted) return;
      setState(() => _message = updated);
      widget.onMessageUpdated?.call(updated);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không gửi được phản hồi: $error')),
      );
    } finally {
      if (mounted) setState(() => _reacting = false);
    }
  }

  String _formatClock(DateTime? dt) {
    if (dt == null) return 'Hôm nay';
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatSeconds(Duration d) {
    final total = d.inSeconds.clamp(0, 59);
    return '00:${total.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = _message.noteTheme;
    final totalDuration = _duration > Duration.zero
        ? _duration
        : Duration(seconds: (_message.audioDurationSec ?? 10).round().clamp(1, 10));
    final progress = totalDuration.inMilliseconds > 0
        ? (_position.inMilliseconds / totalDuration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          AnimatedRotation(
            turns: _isPlaying ? 0 : -0.0022,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [theme.paperTop, theme.paperBottom],
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  topRight: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                  bottomRight: Radius.circular(28),
                ),
                border: Border.all(color: theme.paperBorder, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF433012).withValues(alpha: 0.14),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: CustomPaint(
                        size: const Size(24, 24),
                        painter: _CornerFoldPainter(color: theme.tapeColor),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                'Thông điệp hôm nay',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: _inkCharcoal,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '${_formatClock(_message.updatedAt ?? _message.createdAt)} · ${_message.caregiverName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _inkMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          height: 1,
                          color: _inkCharcoal.withValues(alpha: 0.10),
                        ),
                        if (_message.hasText) ...[
                          const SizedBox(height: 14),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Text(
                              _message.text!,
                              style: const TextStyle(
                                fontFamily: 'serif',
                                fontSize: 18.5,
                                height: 1.48,
                                fontWeight: FontWeight.w600,
                                color: _inkCharcoal,
                              ),
                            ),
                          ),
                        ],
                        if (_message.hasAudio) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: theme.accentColor.withValues(alpha: 0.22),
                              ),
                            ),
                            child: Row(
                              children: [
                                InkWell(
                                  key: const Key('daily-note-play-button'),
                                  onTap: _toggleAudio,
                                  customBorder: const CircleBorder(),
                                  child: Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: theme.accentColor,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: theme.accentColor
                                              .withValues(alpha: 0.28),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: _loadingAudio
                                        ? const Padding(
                                            padding: EdgeInsets.all(16),
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2.5,
                                            ),
                                          )
                                        : Icon(
                                            _isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 32,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: SizedBox(
                                              height: 28,
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: List.generate(
                                                  _waveBars.length,
                                                  (i) {
                                                    final barProgress =
                                                        (i + 1) / _waveBars.length;
                                                    final active =
                                                        _isPlaying ||
                                                            progress > 0
                                                        ? barProgress <=
                                                            progress
                                                        : false;
                                                    return Expanded(
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 1.4,
                                                            ),
                                                        child: Container(
                                                          height:
                                                              26 * _waveBars[i],
                                                          decoration: BoxDecoration(
                                                            color: active
                                                                ? theme
                                                                    .accentColor
                                                                : _inkMuted
                                                                    .withValues(
                                                                      alpha:
                                                                          0.28,
                                                                    ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                      4,
                                                                    ),
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            '${_formatSeconds(_position)} / ${_formatSeconds(totalDuration)}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: _inkCharcoal,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _audioError ??
                                            (_isPlaying
                                                ? 'Đang phát lời nhắn của ${_message.caregiverName}'
                                                : 'Chạm nút tròn để nghe ghi âm'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: _audioError != null
                                              ? const Color(0xFFB91C1C)
                                              : _inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: InkWell(
                                key: const Key('daily-note-heart-button'),
                                onTap: _reacting ? null : _toggleHeart,
                                borderRadius: BorderRadius.circular(24),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _message.isHearted
                                        ? _heartRose
                                        : Colors.white.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: _message.isHearted
                                          ? _heartRose
                                          : _inkMuted.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _message.isHearted
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        size: 18,
                                        color: _message.isHearted
                                            ? Colors.white
                                            : _heartRose,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _message.isHearted
                                              ? 'Đã gửi tim cảm ơn'
                                              : 'Gửi tim cảm ơn',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: _message.isHearted
                                                ? Colors.white
                                                : _inkCharcoal,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (_message.isAcknowledged) ...[
                              const SizedBox(width: 8),
                              const Text(
                                'Đã xem',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _inkMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Miếng băng dính gắn đầu tờ sticky note
          Positioned(
            top: -10,
            child: Transform.rotate(
              angle: -0.04,
              child: IgnorePointer(
                child: Container(
                  width: 84,
                  height: 22,
                  decoration: BoxDecoration(
                    color: theme.tapeColor.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF433012).withValues(alpha: 0.10),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerFoldPainter extends CustomPainter {
  const _CornerFoldPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width, 0)
      ..lineTo(0, size.height)
      ..lineTo(size.width * 0.72, size.height)
      ..quadraticBezierTo(
        size.width,
        size.height,
        size.width,
        size.height * 0.72,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = color.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _CornerFoldPainter oldDelegate) =>
      oldDelegate.color != color;
}
