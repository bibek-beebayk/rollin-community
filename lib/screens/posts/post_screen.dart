import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import '../../widgets/user_avatar.dart';
import '../social/social_widgets.dart';
import 'post_card.dart';

/// A post with its comments and replies.
class PostScreen extends StatefulWidget {
  final ApiClient api;
  final int myId;
  final int postId;

  const PostScreen(
      {super.key, required this.api, required this.myId, required this.postId});

  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  SocialApi get _social => SocialApi(widget.api);

  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  FeedPost? _post;
  List<PostComment> _comments = [];
  PostComment? _replyingTo;
  PostComment? _editing;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final (post, comments) = await (
        _social.post(widget.postId),
        _social.comments(widget.postId),
      ).wait;
      if (!mounted) return;
      setState(() {
        _post = post;
        _comments = comments;
      });
    } on ParallelWaitError catch (e) {
      final first = e.errors.$1 ?? e.errors.$2;
      if (mounted) setState(() => _error = errorText(first!.error));
    }
  }

  void _startReply(PostComment comment) {
    setState(() {
      if (_editing != null) _input.clear();
      _editing = null;
      _replyingTo = comment;
    });
    _inputFocus.requestFocus();
  }

  void _startEdit(PostComment comment) {
    setState(() {
      _replyingTo = null;
      _editing = comment;
      _input.text = comment.content;
    });
    _inputFocus.requestFocus();
  }

  void _cancel() => setState(() {
        if (_editing != null) _input.clear();
        _editing = null;
        _replyingTo = null;
      });

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final editing = _editing;
    final sent = await tryAction(
      context,
      () => editing != null
          ? _social.editComment(widget.postId, editing.id, text)
          : _social.addComment(widget.postId, text,
              parentId: _replyingTo?.id),
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!sent) return;
    _input.clear();
    _inputFocus.unfocus();
    _cancel();
    await _load();
  }

  Future<void> _delete(PostComment comment) async {
    final confirmed = await confirmAction(context,
        title: 'Delete comment?',
        message: comment.replies.isEmpty
            ? 'This can’t be undone.'
            : 'Its replies are deleted too.',
        action: 'Delete');
    if (!confirmed || !mounted) return;
    if (await tryAction(context,
        () => _social.deleteComment(widget.postId, comment.id))) {
      if (!mounted) return;
      _cancel();
      await _load();
    }
  }

  List<Widget> _thread(PostComment comment, int depth) => [
        Padding(
          padding: EdgeInsets.only(left: 36.0 * depth.clamp(0, 3), bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => openProfile(
                    context, widget.api, widget.myId, comment.author.id),
                child: UserAvatar(
                    name: comment.author.username,
                    image: comment.author.picture,
                    radius: 14),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: PersonName(comment.author)),
                        const SizedBox(width: 8),
                        if (comment.createdAt != null)
                          Text(
                              formatRelativeTime(
                                  comment.createdAt!, DateTime.now()),
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(comment.content),
                    InkWell(
                      onTap: () => _startReply(comment),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text('Reply',
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.primaryLight)),
                      ),
                    ),
                  ],
                ),
              ),
              if (comment.author.id == widget.myId)
                PopupMenuButton<String>(
                  tooltip: 'Comment options',
                  iconSize: 18,
                  onSelected: (choice) => choice == 'edit'
                      ? _startEdit(comment)
                      : _delete(comment),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
            ],
          ),
        ),
        for (final reply in comment.replies) ..._thread(reply, depth + 1),
      ];

  Widget _composer() {
    final label = _editing != null
        ? 'Editing your comment'
        : _replyingTo != null
            ? 'Replying to ${_replyingTo!.author.username}'
            : null;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (label != null)
              Row(
                children: [
                  Expanded(
                    child: Text(label,
                        style: const TextStyle(
                            fontSize: 12, color: AppTheme.textSecondary)),
                  ),
                  IconButton(
                    tooltip: 'Cancel',
                    iconSize: 18,
                    icon: const Icon(Icons.close),
                    onPressed: _cancel,
                  ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    focusNode: _inputFocus,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration:
                        const InputDecoration(hintText: 'Write a comment'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send comment',
                  icon: const Icon(Icons.send),
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final post = _post;
    if (post == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                PostCard(
                  api: widget.api,
                  myId: widget.myId,
                  post: post,
                  full: true,
                  onChanged: _load,
                  onDeleted: () => Navigator.pop(context),
                ),
                const SectionTitle('Comments'),
                if (_comments.isEmpty)
                  const Text('No comments yet. Be the first.',
                      style: TextStyle(color: AppTheme.textSecondary)),
                for (final comment in _comments) ..._thread(comment, 0),
              ],
            ),
          ),
        ),
        _composer(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(title: const Text('Post')),
        body: _body(),
      );
}
