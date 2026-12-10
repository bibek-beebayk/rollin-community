import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import '../../api/api_client.dart';
import '../../models/home.dart';
import '../../theme/app_theme.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';

/// The "Start here" video. A large card until it is watched or skipped, then a
/// small row; closing the card hides it until a new video is published.
class IntroVideoCard extends StatefulWidget {
  final ApiClient api;
  final int userId;

  const IntroVideoCard({super.key, required this.api, required this.userId});

  @override
  State<IntroVideoCard> createState() => _IntroVideoCardState();
}

class _IntroVideoCardState extends State<IntroVideoCard> {
  IntroVideo? _video;

  /// `skipped`, `watched`, `dismissed`, or null for a video not seen yet.
  String? _state;

  String get _key => 'intro_video_${widget.userId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final video = IntroVideo.fromJson(asMap(
          unwrapData(await widget.api.get('/api/auth/intro-video/'))));
      if (video == null) return;
      final prefs = await SharedPreferences.getInstance();
      // Stored as "revision:state".
      final stored = (prefs.getString(_key) ?? '').split(':');
      if (!mounted) return;
      setState(() {
        _video = video;
        _state = stored.length == 2 && asInt(stored[0]) >= video.revision
            ? stored[1]
            : null;
      });
    } catch (e) {
      // The video is optional, so the home page simply goes without it.
      debugPrint('Intro video unavailable: $e');
    }
  }

  Future<void> _mark(String state) async {
    final video = _video;
    if (video == null || !mounted) return;
    setState(() => _state = state);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, '${video.revision}:$state');
  }

  void _play() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _IntroPlayerScreen(
        video: _video!,
        onWatched: () => _mark('watched'),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;
    if (video == null || _state == 'dismissed') return const SizedBox.shrink();
    final seconds = video.durationSeconds;
    final length = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

    if (_state != null) {
      return Panel(
        padding: EdgeInsets.zero,
        onTap: _play,
        child: ListTile(
          leading: const Icon(Icons.play_circle_fill, color: AppTheme.accent),
          title: Text('Rollin intro · $length'),
          subtitle: _state == 'watched' ? const Text('✓ Watched') : null,
          trailing: const Text('Watch'),
        ),
      );
    }

    final poster = video.posterUrl;
    return Panel(
      borderColor: AppTheme.accent.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('START HERE',
                    style: TextStyle(
                        color: AppTheme.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                tooltip: 'Dismiss intro',
                onPressed: () => _mark('dismissed'),
              ),
            ],
          ),
          if (poster != null)
            GestureDetector(
              onTap: _play,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  poster,
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Text(video.title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text('$seconds seconds · plays with sound',
              style: const TextStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _play,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Play intro'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _mark('skipped'),
                child: const Text('Skip for now'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IntroPlayerScreen extends StatefulWidget {
  final IntroVideo video;
  final VoidCallback onWatched;

  const _IntroPlayerScreen({required this.video, required this.onWatched});

  @override
  State<_IntroPlayerScreen> createState() => _IntroPlayerScreenState();
}

class _IntroPlayerScreenState extends State<_IntroPlayerScreen> {
  late final VideoPlayerController _controller;
  ChewieController? _chewie;
  bool _failed = false;
  bool _watched = false;

  @override
  void initState() {
    super.initState();
    _controller =
        VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl));
    _start();
  }

  Future<void> _start() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      _controller.addListener(_trackProgress);
      setState(() {
        _chewie = ChewieController(
          videoPlayerController: _controller,
          autoPlay: true,
          aspectRatio: _controller.value.aspectRatio,
        );
      });
    } catch (e) {
      debugPrint('Intro video failed to play: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _trackProgress() {
    final value = _controller.value;
    if (!_watched &&
        value.duration > Duration.zero &&
        value.position >= value.duration * 0.9) {
      _watched = true;
      widget.onWatched();
    }
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.video.title)),
      body: SafeArea(
        child: Center(
          child: _failed
              ? const Text('This video could not be played.')
              : _chewie != null
                  ? Chewie(controller: _chewie!)
                  : const CircularProgressIndicator(),
        ),
      ),
    );
  }
}
