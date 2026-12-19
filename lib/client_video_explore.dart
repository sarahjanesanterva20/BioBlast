import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'common.dart';
import 'gen_sim.dart';
import 'gsessions.dart';

/// Plays the client-supplied MP4 for the selected BioBlast session.
/// The Explore step is saved only after the entire video finishes.
class ClientVideoExploreScreen extends StatefulWidget {
  final int session;

  const ClientVideoExploreScreen({super.key, required this.session});

  @override
  State<ClientVideoExploreScreen> createState() =>
      _ClientVideoExploreScreenState();
}

class _ClientVideoExploreScreenState extends State<ClientVideoExploreScreen> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  bool _completed = false;
  bool _revealed = false;
  bool _muted = false;
  String? _error;
  int _lastSecond = -1;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset(
      'assets/videos/session_${widget.session}.mp4',
    );
    _controller.addListener(_onVideoTick);
    _loadVideo();
  }

  Future<void> _loadVideo() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(false);
      if (!mounted) return;
      setState(() => _ready = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Cannot load this session video: $e');
    }
  }

  void _onVideoTick() {
    if (!mounted || !_controller.value.isInitialized) return;
    final value = _controller.value;
    final duration = value.duration;
    final position = value.position;

    // A finished video unlocks the Simulate step for this student/session.
    // Do not use the old 120-second simulated timer: video lengths vary.
    final atEnd = duration > Duration.zero &&
        position >= duration - const Duration(milliseconds: 400) &&
        !value.isPlaying;
    if (atEnd && !_completed) {
      Store.cur = widget.session;
      Store.mark('explore');
      setState(() => _completed = true);
    }

    final seconds = position.inSeconds;
    if (seconds != _lastSecond) {
      _lastSecond = seconds;
      setState(() {});
    }
  }

  Future<void> _playPause() async {
    if (!_ready) return;
    if (_controller.value.isPlaying) {
      await _controller.pause();
    } else {
      if (_completed) {
        await _controller.seekTo(Duration.zero);
        setState(() {
          _completed = false;
          _revealed = false;
        });
      }
      await _controller.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _replay() async {
    if (!_ready) return;
    await _controller.pause();
    await _controller.seekTo(Duration.zero);
    if (!mounted) return;
    setState(() {
      // Previously earned Explore completion is NOT deleted.
      _completed = false;
      _revealed = false;
    });
    await _controller.play();
  }

  String _format(Duration d) {
    final total = d.inSeconds;
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _controller.removeListener(_onVideoTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = specFor(widget.session);
    final title = spec?.hubTitle ?? 'Session ${widget.session}';
    final value = _controller.value;
    final progress = _ready && value.duration > Duration.zero
        ? (value.position.inMilliseconds / value.duration.inMilliseconds)
            .clamp(0.0, 1.0)
            .toDouble()
        : 0.0;

    return Stage(
      child: Column(
        children: [
          TopBar(title: 'Session ${widget.session}: $title - EXPLORE'),
          const SizedBox(height: 9),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 7,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: panelDeco(border: cBlue),
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ColoredBox(
                                color: Colors.black,
                                child: Center(
                                  child: _error != null
                                      ? Padding(
                                          padding: const EdgeInsets.all(18),
                                          child: Text(
                                            _error!,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.orangeAccent,
                                              fontSize: 16,
                                            ),
                                          ),
                                        )
                                      : !_ready
                                          ? const CircularProgressIndicator(
                                              color: cGreen,
                                            )
                                          : AspectRatio(
                                              aspectRatio: value.aspectRatio,
                                              child: VideoPlayer(_controller),
                                            ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 9),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              color: cGreen,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              IconButton(
                                tooltip: value.isPlaying ? 'Pause' : 'Play',
                                onPressed: _ready ? _playPause : null,
                                color: cGreen,
                                icon: Icon(value.isPlaying
                                    ? Icons.pause_circle_filled
                                    : Icons.play_circle_fill),
                                iconSize: 34,
                              ),
                              IconButton(
                                tooltip: 'Replay video',
                                onPressed: _ready ? _replay : null,
                                color: cBlue,
                                icon: const Icon(Icons.replay),
                                iconSize: 29,
                              ),
                              IconButton(
                                tooltip: _muted ? 'Unmute' : 'Mute',
                                onPressed: _ready
                                    ? () async {
                                        final next = !_muted;
                                        await _controller.setVolume(next ? 0 : 1);
                                        if (mounted) setState(() => _muted = next);
                                      }
                                    : null,
                                color: cBlue,
                                icon: Icon(_muted
                                    ? Icons.volume_off
                                    : Icons.volume_up),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${_format(value.position)} / ${_format(value.duration)}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Spacer(),
                              if (_completed)
                                const Row(
                                  children: [
                                    Icon(Icons.check_circle, color: cGreen),
                                    SizedBox(width: 6),
                                    Text('Video completed',
                                        style: TextStyle(
                                          color: cGreen,
                                          fontWeight: FontWeight.bold,
                                        )),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 3,
                    child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: panelDeco(
                        border: _completed ? cGreen : cBlue,
                      ),
                      child: _completed
                          ? SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Check Your Understanding',
                                    style: TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w900,
                                        color: cGreen),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    spec?.quiz ?? 'What did you learn?',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  GlowButton(
                                    label: _revealed
                                        ? 'Answer shown'
                                        : 'Reveal answer',
                                    width: 230,
                                    font: 16,
                                    height: 43,
                                    color: cBlue,
                                    onTap: () =>
                                        setState(() => _revealed = true),
                                  ),
                                  if (_revealed) ...[
                                    const SizedBox(height: 14),
                                    Text(
                                      spec?.quizAnswer ?? '',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        color: cGreen,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            )
                          : const Center(
                              child: Text(
                                'Watch the complete video to unlock Simulate and view a review question.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          GlowButton(
            label: 'Continue to Simulate',
            icon: Icons.arrow_forward,
            color: cGreen,
            width: 320,
            height: 43,
            font: 18,
            locked: !_completed,
            onTap: () {
              Store.cur = widget.session;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => GenSimScreen(session: widget.session),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
