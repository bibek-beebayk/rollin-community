import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import 'post_card.dart';
import 'post_editor_screen.dart';

class MyPostsScreen extends StatefulWidget {
  final ApiClient api;
  final int myId;

  const MyPostsScreen({super.key, required this.api, required this.myId});

  @override
  State<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends State<MyPostsScreen> {
  int _generation = 0;

  Future<void> _write() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => PostEditorScreen(api: widget.api)));
    if (saved == true && mounted) setState(() => _generation++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('My posts'),
        actions: [
          IconButton(
              tooltip: 'New post',
              icon: const Icon(Icons.edit_square),
              onPressed: _write),
        ],
      ),
      body: AsyncView<List<FeedPost>>(
        key: ValueKey(_generation),
        load: SocialApi(widget.api).myPosts,
        builder: (context, posts, reload) => [
          if (posts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Text('You haven’t posted anything yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textSecondary)),
            ),
          for (final post in posts)
            PostCard(
              key: ValueKey(post.id),
              api: widget.api,
              myId: widget.myId,
              post: post,
              onChanged: reload,
              onDeleted: reload,
            ),
        ],
      ),
    );
  }
}
