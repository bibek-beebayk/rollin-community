import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import '../../widgets/user_avatar.dart';
import '../post_details_screen.dart' show DetailVideoPlayer;
import '../social/social_widgets.dart';
import 'post_editor_screen.dart';
import 'post_screen.dart';
import 'share_sheet.dart';

/// A post with its like, comment and share buttons.
class PostCard extends StatefulWidget {
  final ApiClient api;
  final int myId;
  final FeedPost post;

  /// Shows the whole text, and doesn't open the post when tapped.
  final bool full;

  /// Called after the post was edited, or something changed while it was open.
  final VoidCallback onChanged;
  final VoidCallback onDeleted;

  const PostCard({
    super.key,
    required this.api,
    required this.myId,
    required this.post,
    required this.onChanged,
    required this.onDeleted,
    this.full = false,
  });

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  SocialApi get _social => SocialApi(widget.api);
  bool _liking = false;

  Future<void> _like() async {
    if (_liking) return;
    _liking = true;
    await tryAction(
        context,
        () => _social.toggleLike(widget.post, () {
              if (mounted) setState(() {});
            }));
    _liking = false;
  }

  Future<void> _open() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PostScreen(
            api: widget.api, myId: widget.myId, postId: widget.post.id)));
    if (mounted) widget.onChanged();
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) =>
            PostEditorScreen(api: widget.api, post: widget.post)));
    if (saved == true && mounted) widget.onChanged();
  }

  Future<void> _delete() async {
    final confirmed = await confirmAction(context,
        title: 'Delete post?',
        message: 'This removes the post for everyone.',
        action: 'Delete');
    if (!confirmed || !mounted) return;
    if (await tryAction(
        context, () => _social.deletePost(widget.post.id))) {
      if (mounted) widget.onDeleted();
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final text = post.text;
    final mine = post.author.id == widget.myId;
    final link = Uri.tryParse(post.link ?? '');
    final canOpenLink =
        link != null && (link.isScheme('http') || link.isScheme('https'));
    const muted = TextStyle(fontSize: 12, color: AppTheme.textSecondary);
    return Panel(
      onTap: widget.full ? null : _open,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => openProfile(
                      context, widget.api, widget.myId, post.author.id),
                  child: Row(
                    children: [
                      UserAvatar(
                          name: post.author.username,
                          image: post.author.picture,
                          radius: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PersonName(post.author),
                            Text(
                              [
                                if (post.createdAt != null)
                                  formatRelativeTime(
                                      post.createdAt!, DateTime.now()),
                                if (mine && post.visibility == 'private')
                                  'Only you',
                                if (mine && post.visibility == 'connections')
                                  'Connections',
                              ].join(' · '),
                              style: muted,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (mine)
                PopupMenuButton<String>(
                  tooltip: 'Post options',
                  onSelected: (choice) =>
                      choice == 'edit' ? _edit() : _delete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
            ],
          ),
          if (post.title.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(post.title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
          ],
          if (text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              text,
              maxLines: widget.full ? null : 5,
              overflow: widget.full ? null : TextOverflow.ellipsis,
              style: const TextStyle(height: 1.4),
            ),
          ],
          if (post.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PostImages(post.images),
          ] else if (post.video != null) ...[
            const SizedBox(height: 10),
            DetailVideoPlayer(videoUrl: mediaUrl(post.video)!),
          ],
          if (canOpenLink) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(
                  post.linkLabel.isEmpty ? 'Open link' : post.linkLabel),
              onPressed: () =>
                  launchUrl(link, mode: LaunchMode.externalApplication),
            ),
          ],
          Row(
            children: [
              TextButton.icon(
                key: ValueKey('like-${post.id}'),
                onPressed: _like,
                icon: Icon(
                    post.isLiked ? Icons.favorite : Icons.favorite_border,
                    size: 20,
                    color: post.isLiked ? Colors.pinkAccent : null),
                label: Text('${post.likeCount}'),
              ),
              TextButton.icon(
                onPressed: widget.full ? null : _open,
                icon: const Icon(Icons.mode_comment_outlined, size: 20),
                label: Text('${post.commentCount}'),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Share to chats',
                icon: const Icon(Icons.send_outlined, size: 20),
                onPressed: () => showShareSheet(context, _social, post.id),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One picture, or several to swipe through. Tap to zoom.
class _PostImages extends StatefulWidget {
  final List<PostImage> images;

  const _PostImages(this.images);

  @override
  State<_PostImages> createState() => _PostImagesState();
}

class _PostImagesState extends State<_PostImages> {
  int _page = 0;

  Widget _image(PostImage image) {
    final url = mediaUrl(image.url)!;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black),
          body: InteractiveViewer(
              maxScale: 4, child: Center(child: Image.network(url))),
        ),
      )),
      child: Image.network(
        url,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (_, __, ___) => const Center(
            child: Icon(Icons.broken_image_outlined, color: Colors.white38)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final page = _page.clamp(0, images.length - 1);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: images.length == 1
            ? _image(images.first)
            : Stack(
                children: [
                  PageView(
                    onPageChanged: (page) => setState(() => _page = page),
                    children: [for (final image in images) _image(image)],
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text('${page + 1}/${images.length}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
