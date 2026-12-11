import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/chat.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/user_avatar.dart';
import '../posts/post_screen.dart';

/// A shared post inside a chat bubble. Tap to open it.
class SharedPostCard extends StatelessWidget {
  final PostShare share;

  const SharedPostCard(this.share, {super.key});

  void _open(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    if (user == null) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PostScreen(
            api: auth.apiClient, myId: user.id, postId: share.postId)));
  }

  @override
  Widget build(BuildContext context) {
    final image = mediaUrl(share.imageUrl);
    const faded = TextStyle(fontSize: 12, color: Colors.white70);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 240),
      child: Material(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (image != null)
                Image.network(
                  image,
                  height: 130,
                  width: 240,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        share.author.isEmpty
                            ? 'Shared post'
                            : 'Post by ${share.author}',
                        style: faded),
                    if (share.title.isNotEmpty)
                      Text(share.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    if (share.excerpt.isNotEmpty)
                      Text(share.excerpt,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: faded),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
