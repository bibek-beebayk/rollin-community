import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/content.dart';
import '../../services/content_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/panels.dart';
import '../../widgets/staff_dialogs.dart';
import '../posts/post_screen.dart';

/// Hide, restore, pin and delete members' posts.
class ModerationScreen extends StatefulWidget {
  final ContentApi content;
  final int myId;

  const ModerationScreen(
      {super.key, required this.content, required this.myId});

  @override
  State<ModerationScreen> createState() => _ModerationScreenState();
}

class _ModerationScreenState extends State<ModerationScreen> {
  static const _tabs = {
    'recent': 'Recent',
    'pinned': 'Pinned',
    'hidden': 'Hidden',
    'staff': 'Staff',
  };

  final _search = TextEditingController();
  Timer? _debounce;
  String _tab = 'recent';

  List<StaffPost> _items = [];
  int? _next;
  int _pinned = 0;
  int _hidden = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _busy = false;
  String? _error;

  /// Replies to an older request are ignored.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload({bool quietly = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = !quietly;
      _loadingMore = false;
      _error = null;
    });
    try {
      final page =
          await widget.content.posts(tab: _tab, search: _search.text);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.results;
        _next = page.nextOffset;
        _pinned = page.pinnedCount;
        _hidden = page.hiddenCount;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [];
        _next = null;
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final offset = _next;
    if (offset == null || _loadingMore) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.content
          .posts(tab: _tab, search: _search.text, offset: offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items, ...page.results];
        _next = page.nextOffset;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _act(StaffPost post, String action) async {
    var reason = '';
    if (action == 'hide' || action == 'delete') {
      final delete = action == 'delete';
      final given = await askReason(
        context,
        title: delete ? 'Delete this post?' : 'Hide this post?',
        message: delete
            ? 'This permanently removes the post and its comments.'
            : 'Members will no longer see it. You can restore it later.',
        button: delete ? 'Delete post' : 'Hide post',
      );
      if (given == null) return;
      reason = given;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.content.moderate(post.id, action, reason: reason);
      messenger.showSnackBar(SnackBar(
          content: Text(switch (action) {
        'hide' => 'Post hidden',
        'restore' => 'Post restored',
        'pin' => 'Post pinned',
        'unpin' => 'Post unpinned',
        _ => 'Post deleted',
      })));
      if (mounted) await _reload(quietly: true);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _open(StaffPost post) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PostScreen(
              api: widget.content.api, myId: widget.myId, postId: post.id),
        ),
      );

  String _tabLabel(String key) {
    final count = key == 'pinned'
        ? _pinned
        : key == 'hidden'
            ? _hidden
            : 0;
    return count > 0 ? '${_tabs[key]} ($count)' : _tabs[key]!;
  }

  @override
  Widget build(BuildContext context) {
    final top = <Widget>[
      TextField(
        controller: _search,
        onChanged: (_) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 400), _reload);
        },
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'Search posts or authors',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final key in _tabs.keys)
            ChoiceChip(
              label: Text(_tabLabel(key)),
              selected: _tab == key,
              selectedColor: AppTheme.primary,
              labelStyle: const TextStyle(color: Colors.white),
              showCheckmark: false,
              onSelected: (_) {
                _tab = key;
                _reload();
              },
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null)
        Panel(
          borderColor: Colors.redAccent,
          child: Column(
            children: [
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _reload, child: const Text('Retry')),
            ],
          ),
        )
      else if (_items.isEmpty)
        const Panel(child: Text('No posts here.')),
    ];
    final rows = _loading ? const <StaffPost>[] : _items;
    final more = !_loading && _next != null;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Post moderation')),
      body: RefreshIndicator(
        onRefresh: () => _reload(quietly: true),
        color: AppTheme.accent,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: top.length + rows.length + (more ? 1 : 0),
          itemBuilder: (context, index) {
            if (index < top.length) return top[index];
            final i = index - top.length;
            if (i < rows.length) return _tile(rows[i]);
            return Center(
              child: TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Loading...' : 'Load more'),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _tile(StaffPost post) {
    final details = [
      '${post.likes} likes',
      '${post.comments} comments',
      if (post.isPinned) 'Pinned',
      if (!post.isVisible) 'Hidden',
    ].join(' · ');
    return Panel(
      // Hidden posts can't be opened as members see them.
      onTap: post.isVisible ? () => _open(post) : null,
      borderColor:
          post.isVisible ? null : Colors.redAccent.withValues(alpha: 0.5),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    post.author,
                    if (post.createdAt case final at?) shortAge(at),
                  ].join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              PopupMenuButton<String>(
                color: AppTheme.surface,
                enabled: !_busy,
                tooltip: 'Moderate',
                onSelected: (action) => _act(post, action),
                itemBuilder: (_) => [
                  if (post.isVisible) ...[
                    PopupMenuItem(
                      value: post.isPinned ? 'unpin' : 'pin',
                      child: Text(post.isPinned ? 'Unpin' : 'Pin'),
                    ),
                    const PopupMenuItem(value: 'hide', child: Text('Hide')),
                  ] else
                    const PopupMenuItem(
                        value: 'restore', child: Text('Restore')),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete',
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(post.excerpt.isEmpty ? '(No text)' : post.excerpt,
                maxLines: 4, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(height: 6),
          Text(details,
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ],
      ),
    );
  }
}
