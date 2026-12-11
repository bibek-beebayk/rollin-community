import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/section.dart';
import '../../widgets/user_avatar.dart';
import '../chat/open_chat.dart';
import '../posts/post_card.dart';
import 'social_widgets.dart';

/// Another member's profile and posts.
class UserProfileScreen extends StatefulWidget {
  final ApiClient api;
  final int myId;
  final int userId;

  const UserProfileScreen(
      {super.key, required this.api, required this.myId, required this.userId});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  SocialApi get _social => SocialApi(widget.api);
  bool _busy = false;
  int _postsGeneration = 0;

  /// The profile, plus the id of their request to you if there is one.
  Future<(Person, int?)> _load() async {
    final person = await _social.profile(widget.userId);
    int? requestId;
    if (person.connectionStatus == 'pending_incoming') {
      for (final connection in await _social.connections()) {
        if (connection.isIncoming(widget.myId) &&
            connection.requester.id == person.id) {
          requestId = connection.id;
        }
      }
    }
    return (person, requestId);
  }

  Future<void> _act(
      Future<void> Function() action, Future<void> Function() reload) async {
    setState(() => _busy = true);
    await tryAction(context, action);
    await reload();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _message(Person person) async {
    setState(() => _busy = true);
    await tryAction(context, () async {
      final room = await _social.directChat(person);
      if (!mounted) return;
      await openChat(context, room);
    });
    if (mounted) setState(() => _busy = false);
  }

  List<Widget> _actions(
      Person person, int? requestId, Future<void> Function() reload) {
    VoidCallback? run(Future<void> Function() action) =>
        _busy ? null : () => _act(action, reload);
    return [
      if (person.canChat)
        FilledButton.icon(
          icon: const Icon(Icons.chat_bubble_outline, size: 18),
          label: const Text('Message'),
          onPressed: _busy ? null : () => _message(person),
        ),
      if (requestId != null) ...[
        OutlinedButton(
          onPressed: run(() => _social.accept(requestId)),
          child: const Text('Accept request'),
        ),
        TextButton(
          onPressed: run(() => _social.reject(requestId)),
          child: const Text('Reject'),
        ),
      ] else if (person.connectionStatus == 'pending_outgoing')
        OutlinedButton(
          onPressed: run(() => _social.disconnect(person.id)),
          child: const Text('Unsend request'),
        )
      else if (person.connectionStatus == 'connected')
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  final confirmed = await confirmAction(context,
                      title: 'Disconnect?',
                      message:
                          'Remove ${person.username} from your connections?',
                      action: 'Disconnect');
                  if (confirmed && mounted) {
                    await _act(() => _social.disconnect(person.id), reload);
                  }
                },
          child: const Text('Disconnect'),
        )
      // Staff can't be connected with.
      else if (!person.isStaff &&
          (person.connectionStatus == 'none' ||
              person.connectionStatus == 'rejected'))
        OutlinedButton(
          onPressed: run(() => _social.connect(person.id)),
          child: const Text('Connect'),
        ),
    ];
  }

  String _status(String status) => switch (status) {
        'connected' => 'Connected',
        'pending_outgoing' => 'Request sent',
        'pending_incoming' => 'Wants to connect with you',
        'blocked' => 'Blocked',
        'self' => 'This is you',
        _ => 'Not connected',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Profile')),
      body: AsyncView<(Person, int?)>(
        load: _load,
        builder: (context, data, reload) {
          final (person, requestId) = data;
          final isSelf = person.id == widget.myId;
          return [
            Panel(
              child: Column(
                children: [
                  UserAvatar(
                      name: person.username,
                      image: person.picture,
                      radius: 44),
                  const SizedBox(height: 10),
                  PersonName(person,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  if (person.headline.isNotEmpty)
                    Text(person.headline,
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (person.joinedAt != null)
                        'Joined ${DateFormat('MMM yyyy').format(person.joinedAt!.toLocal())}',
                      if (!isSelf) _status(person.connectionStatus),
                    ].join(' · '),
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  if (!isSelf) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: _actions(person, requestId, reload),
                    ),
                  ],
                ],
              ),
            ),
            const SectionTitle('Posts'),
            Section<List<FeedPost>>(
              name: 'posts',
              generation: _postsGeneration,
              load: () => _social.postsBy(person.id),
              builder: (context, posts, _) => Column(
                children: [
                  if (posts.isEmpty)
                    const Text('No posts to show.',
                        style: TextStyle(color: AppTheme.textSecondary)),
                  for (final post in posts)
                    PostCard(
                      key: ValueKey(post.id),
                      api: widget.api,
                      myId: widget.myId,
                      post: post,
                      onChanged: () => setState(() => _postsGeneration++),
                      onDeleted: () => setState(() => _postsGeneration++),
                    ),
                ],
              ),
            ),
          ];
        },
      ),
    );
  }
}
