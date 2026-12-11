import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../providers/auth_provider.dart';
import '../../services/social_api.dart';
import '../../theme/player_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import '../social/connections_screen.dart';
import 'my_posts_screen.dart';
import 'post_card.dart';
import 'post_editor_screen.dart';

/// The player's Posts tab.
class PostsScreen extends StatelessWidget {
  const PostsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    if (user == null) return const SizedBox.shrink();
    return PostsView(api: auth.apiClient, myId: user.id);
  }
}

enum FeedTab {
  forYou('For You', 'No posts yet.'),
  connections('Connections', 'No posts from your connections yet.'),
  official('Official', 'No official posts yet.');

  final String label;
  final String emptyMessage;

  const FeedTab(this.label, this.emptyMessage);
}

class PostsView extends StatefulWidget {
  final ApiClient api;
  final int myId;

  const PostsView({super.key, required this.api, required this.myId});

  @override
  State<PostsView> createState() => _PostsViewState();
}

class _PostsViewState extends State<PostsView> {
  FeedTab _tab = FeedTab.forYou;

  /// Changing this reloads the feed from scratch.
  int _generation = 0;

  Future<(List<FeedPost>, Set<int>)> _load() async {
    final social = SocialApi(widget.api);
    final posts = social.feed();
    // The feed still works if this fails; the Connections tab is just empty.
    final connected = social
        .connections()
        .then((all) => {
              for (final connection in all)
                if (connection.status == 'accepted')
                  connection.other(widget.myId).id,
            })
        .catchError((Object _) => <int>{});
    return (await posts, await connected);
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() => _generation++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Posts'),
        actions: [
          IconButton(
            tooltip: 'Connections',
            icon: const Icon(Icons.group_outlined),
            onPressed: () => _push(
                ConnectionsScreen(api: widget.api, myId: widget.myId)),
          ),
          IconButton(
            tooltip: 'My posts',
            icon: const Icon(Icons.account_box_outlined),
            onPressed: () =>
                _push(MyPostsScreen(api: widget.api, myId: widget.myId)),
          ),
          IconButton(
            tooltip: 'New post',
            icon: const Icon(Icons.edit_square),
            onPressed: () => _push(PostEditorScreen(api: widget.api)),
          ),
        ],
      ),
      body: AsyncView<(List<FeedPost>, Set<int>)>(
        key: ValueKey(_generation),
        load: _load,
        builder: (context, data, reload) {
          final (posts, connected) = data;
          final visible = switch (_tab) {
            FeedTab.forYou => posts,
            FeedTab.connections => posts
                .where((post) => connected.contains(post.author.id))
                .toList(),
            FeedTab.official =>
              posts.where((post) => post.author.isStaff).toList(),
          };
          return [
            Panel(
              padding: const EdgeInsets.all(12),
              onTap: () => _push(PostEditorScreen(api: widget.api)),
              child: const Row(
                children: [
                  IconTile(Icons.edit_outlined),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Share something with the community',
                        style: TextStyle(color: PlayerColors.muted)),
                  ),
                  Icon(Icons.image_outlined, color: PlayerColors.muted),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SegmentedButton<FeedTab>(
                showSelectedIcon: false,
                segments: [
                  for (final tab in FeedTab.values)
                    ButtonSegment(value: tab, label: Text(tab.label)),
                ],
                selected: {_tab},
                onSelectionChanged: (choice) =>
                    setState(() => _tab = choice.first),
              ),
            ),
            if (visible.isEmpty)
              Panel(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
                child: Column(
                  children: [
                    const IconTile(Icons.forum_outlined),
                    const SizedBox(height: 12),
                    Text(_tab.emptyMessage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: PlayerColors.muted)),
                  ],
                ),
              ),
            for (final post in visible)
              PostCard(
                key: ValueKey(post.id),
                api: widget.api,
                myId: widget.myId,
                post: post,
                onChanged: reload,
                onDeleted: reload,
              ),
          ];
        },
      ),
    );
  }
}
