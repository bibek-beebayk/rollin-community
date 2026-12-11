import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/chat.dart';
import '../../services/social_api.dart';
import '../../utils/format.dart';
import '../../widgets/user_avatar.dart';
import '../social/social_widgets.dart';

const _storyDuration = Duration(seconds: 5);

/// Full-screen stories. Tap the right side to skip, the left to go back, and
/// hold to pause.
class StoryViewerScreen extends StatefulWidget {
  final ApiClient api;
  final List<StoryGroup> groups;
  final int startGroup;

  const StoryViewerScreen({
    super.key,
    required this.api,
    required this.groups,
    this.startGroup = 0,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  SocialApi get _social => SocialApi(widget.api);

  late final AnimationController _timer =
      AnimationController(vsync: this, duration: _storyDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _next();
        });

  late int _group = widget.startGroup;
  late int _story = widget.groups[_group].firstUnviewed;

  /// Stories deleted while watching.
  final Set<int> _deleted = {};
  final Set<int> _seen = {};
  bool _paused = false;

  StoryGroup get _current => widget.groups[_group];

  List<Story> _storiesIn(int group) => widget.groups[group].stories
      .where((story) => !_deleted.contains(story.id))
      .toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  /// Starts the current story's timer once its picture has loaded.
  Future<void> _play() async {
    if (!mounted) return;
    _timer.reset();
    final story = _storiesIn(_group)[_story];
    if (!_current.isOwn && _seen.add(story.id)) {
      // Not worth interrupting anyone if this fails.
      _social.markStoryViewed(story.id).catchError((Object _) {});
    }
    final url = mediaUrl(story.media);
    if (url != null) {
      await precacheImage(NetworkImage(url), context, onError: (_, __) {});
    }
    if (!mounted || _paused) return;
    // The viewer may have moved on while the picture was loading.
    final stories = _storiesIn(_group);
    if (_story < stories.length && stories[_story].id == story.id) {
      _timer.forward(from: 0);
    }
  }

  void _show(int group, int story) {
    setState(() {
      _group = group;
      _story = story;
    });
    _play();
  }

  void _next() {
    if (_story < _storiesIn(_group).length - 1) {
      _show(_group, _story + 1);
      return;
    }
    for (var group = _group + 1; group < widget.groups.length; group++) {
      if (_storiesIn(group).isNotEmpty) return _show(group, 0);
    }
    _close();
  }

  void _previous() {
    if (_story > 0) return _show(_group, _story - 1);
    for (var group = _group - 1; group >= 0; group--) {
      if (_storiesIn(group).isNotEmpty) return _show(group, 0);
    }
    _show(_group, 0);
  }

  void _close() {
    _timer.stop();
    if (mounted) Navigator.pop(context);
  }

  void _pause() {
    _paused = true;
    _timer.stop();
  }

  void _resume() {
    _paused = false;
    _timer.forward();
  }

  Future<void> _delete(Story story) async {
    _pause();
    final confirmed = await confirmAction(context,
        title: 'Delete story?',
        message: 'This removes it for everyone.',
        action: 'Delete');
    if (!mounted) return;
    if (!confirmed ||
        !await tryAction(context, () => _social.deleteStory(story.id))) {
      if (mounted) _resume();
      return;
    }
    if (!mounted) return;
    _paused = false;
    _deleted.add(story.id);
    final left = _storiesIn(_group).length;
    if (left == 0) return _close();
    _show(_group, _story.clamp(0, left - 1));
  }

  @override
  Widget build(BuildContext context) {
    final stories = _storiesIn(_group);
    // Empty only for the moment between the last delete and closing.
    if (stories.isEmpty) return const Scaffold(backgroundColor: Colors.black);
    final story = stories[_story.clamp(0, stories.length - 1)];
    final url = mediaUrl(story.media);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('story'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final width = MediaQuery.of(context).size.width;
                  details.localPosition.dx < width / 3 ? _previous() : _next();
                },
                onLongPressStart: (_) => _pause(),
                onLongPressEnd: (_) => _resume(),
                child: url == null
                    ? const SizedBox.shrink()
                    : Image.network(
                        url,
                        key: ValueKey(story.id),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image_outlined,
                                color: Colors.white38, size: 48)),
                      ),
              ),
            ),
            Positioned(
              left: 12,
              right: 4,
              top: 8,
              child: Column(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < stories.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: AnimatedBuilder(
                              animation: _timer,
                              builder: (_, __) => LinearProgressIndicator(
                                value: i < _story
                                    ? 1
                                    : i == _story
                                        ? _timer.value
                                        : 0,
                                minHeight: 3,
                                color: Colors.white,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      UserAvatar(
                          name: _current.author.username,
                          image: _current.author.picture,
                          radius: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            _current.isOwn ? 'You' : _current.author.username,
                            if (story.createdAt != null)
                              formatRelativeTime(
                                  story.createdAt!, DateTime.now()),
                          ].join(' · '),
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (_current.isOwn)
                        IconButton(
                          tooltip: 'Delete story',
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.white),
                          onPressed: () => _delete(story),
                        ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: _close,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (story.caption.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(10)),
                    child: Text(story.caption,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
