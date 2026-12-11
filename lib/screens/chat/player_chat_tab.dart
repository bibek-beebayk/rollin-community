import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../models/chat.dart';
import '../../models/room.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/social_api.dart';
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import '../../widgets/user_avatar.dart';
import '../social/social_widgets.dart';
import 'browse_groups_screen.dart';
import 'new_message_screen.dart';
import 'open_chat.dart';
import 'stories_row.dart';

/// The player's Community tab.
class PlayerChatTab extends StatelessWidget {
  const PlayerChatTab({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    if (user == null) return const SizedBox.shrink();
    return PlayerChatView(
      api: auth.apiClient,
      myId: user.id,
      username: user.username,
      picture: user.profilePicture ?? user.avatar,
    );
  }
}

/// Stories, support, message requests, direct chats and groups.
class PlayerChatView extends StatefulWidget {
  final ApiClient api;
  final int myId;
  final String username;
  final String? picture;

  const PlayerChatView({
    super.key,
    required this.api,
    required this.myId,
    required this.username,
    this.picture,
  });

  @override
  State<PlayerChatView> createState() => _PlayerChatViewState();
}

class _PlayerChatViewState extends State<PlayerChatView> {
  SocialApi get _social => SocialApi(widget.api);

  List<Room> _requests = [];
  List<StoryGroup> _stories = [];
  String _query = '';
  bool _loading = true;
  String? _error;
  final Set<int> _answering = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // This is a list, so no conversation counts as being read.
      final chats = context.read<ChatProvider>();
      chats.setRouteChatOpen(false);
      final open = chats.currentRoomId;
      if (open != null) chats.disconnectRoom(open);
      _load();
    });
  }

  Future<void> _load() async {
    final chats = context.read<ChatProvider>();
    // Neither of these should stop the chats from showing.
    final requests =
        _social.messageRequests().then<List<Room>?>((rooms) => rooms)
            .catchError((Object _) => null);
    final stories =
        _social.stories().then<List<StoryGroup>?>((groups) => groups)
            .catchError((Object _) => null);
    String? error;
    try {
      await chats.fetchActiveChats(widget.api);
      if (!chats.activeChats.any((room) => room.roomType == 'support')) {
        await chats.joinSupportRoom(widget.api);
        await chats.fetchActiveChats(widget.api);
      }
    } catch (e) {
      error = errorText(e);
    }
    final newRequests = await requests;
    final newStories = await stories;
    if (!mounted) return;
    setState(() {
      _requests = newRequests ?? _requests;
      _stories = newStories ?? _stories;
      _error = error;
      _loading = false;
    });
  }

  Future<void> _open(Room room) async {
    await openChat(context, room);
    if (mounted) await _load();
  }

  Future<void> _newMessage() async {
    final room = await Navigator.of(context).push<Room>(MaterialPageRoute(
        builder: (_) => NewMessageScreen(api: widget.api)));
    if (room != null && mounted) await _open(room);
  }

  Future<void> _browseGroups() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => BrowseGroupsScreen(api: widget.api)));
    if (mounted) await _load();
  }

  Future<void> _answer(Room room, bool accept) async {
    setState(() => _answering.add(room.id));
    await tryAction(
        context, () => _social.answerRequest(room.id, accept: accept));
    if (mounted) await _load();
    if (mounted) setState(() => _answering.remove(room.id));
  }

  String _name(Room room) => room.roomType == 'group'
      ? room.name
      : room.counterpart?.username ?? room.name;

  String _preview(Room room) {
    final text = room.lastMessagePreview;
    if (text == null || text.isEmpty) {
      return room.roomType == 'group'
          ? '${room.groupMemberCount} members'
          : 'No messages yet';
    }
    final mine = room.lastMessageSenderId == widget.myId;
    return '${mine ? 'You: ' : ''}${messagePreview(text)}';
  }

  bool _matches(Room room) {
    final query = _query.toLowerCase();
    return query.isEmpty ||
        _name(room).toLowerCase().contains(query) ||
        _preview(room).toLowerCase().contains(query);
  }

  Widget _badge(int count) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
            color: Colors.red, borderRadius: BorderRadius.circular(10)),
        child: Text(count > 99 ? '99+' : '$count',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold)),
      );

  Widget _row({
    required Key key,
    required Widget avatar,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    DateTime? time,
    int unread = 0,
    Color? borderColor,
    List<Widget> actions = const [],
  }) =>
      Panel(
        key: key,
        onTap: onTap,
        borderColor: borderColor,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: unread > 0 ? Colors.white : PlayerColors.muted,
                      fontWeight: unread > 0 ? FontWeight.w600 : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (actions.isNotEmpty)
              ...actions
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (time != null)
                    Text(formatRelativeTime(time, DateTime.now()),
                        style: const TextStyle(
                            fontSize: 11, color: PlayerColors.muted)),
                  if (unread > 0) ...[
                    const SizedBox(height: 4),
                    _badge(unread),
                  ],
                ],
              ),
          ],
        ),
      );

  /// Support gets the gold-edged card, so help is always easy to find.
  Widget _supportCard(Room room) {
    final waiting = (room.queuePosition ?? 0) > 0;
    final status = waiting
        ? 'You’re #${room.queuePosition} in line'
        : room.staffOnline
            ? 'Online · usually replies in ~5 min'
            : 'Away · replies may be delayed';
    return Padding(
      key: const ValueKey('support'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border:
                Border.all(color: PlayerColors.gold.withValues(alpha: 0.5)),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF4A14A8), Color(0xFF1E0C48)],
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _open(room),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 24,
                    backgroundColor: PlayerColors.gold,
                    child:
                        Icon(Icons.support_agent, color: PlayerColors.onGold),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rollin Support',
                            style: displayStyle(context, 17)),
                        const SizedBox(height: 2),
                        Text(status,
                            style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.8))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (room.unreadCount > 0)
                    _badge(room.unreadCount)
                  else
                    const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _requestRow(Room room) {
    final incoming = room.requestDirection == 'incoming';
    final busy = _answering.contains(room.id);
    return _row(
      key: ValueKey('request-${room.id}'),
      avatar: UserAvatar(
          name: _name(room), image: room.counterpart?.profilePicture ?? room.counterpart?.avatar),
      title: _name(room),
      subtitle: incoming ? 'Wants to chat' : 'Waiting for a reply',
      time: room.lastActivity,
      onTap: () => _open(room),
      actions: [
        if (incoming) ...[
          IconButton(
            tooltip: 'Reject',
            icon: const Icon(Icons.close),
            onPressed: busy ? null : () => _answer(room, false),
          ),
          IconButton.filled(
            tooltip: 'Accept',
            icon: const Icon(Icons.check),
            onPressed: busy ? null : () => _answer(room, true),
          ),
        ],
      ],
    );
  }

  Widget _chatRow(Room room) => _row(
        key: ValueKey('chat-${room.id}'),
        avatar: room.roomType == 'group'
            ? const CircleAvatar(
                backgroundColor: PlayerColors.purple,
                child: Icon(Icons.group, color: Colors.white),
              )
            : Badge(
                isLabelVisible: room.counterpartOnline,
                backgroundColor: Colors.greenAccent,
                smallSize: 11,
                alignment: Alignment.bottomRight,
                child: UserAvatar(
                    name: _name(room), image: room.counterpart?.profilePicture ?? room.counterpart?.avatar),
              ),
        title: _name(room),
        subtitle: _preview(room),
        time: room.lastActivity,
        unread: room.unreadCount,
        onTap: () => _open(room),
      );

  List<Widget> _sections(List<Room> rooms) {
    int newestFirst(Room a, Room b) {
      if (a.unreadCount > 0 != b.unreadCount > 0) {
        return a.unreadCount > 0 ? -1 : 1;
      }
      return (b.lastActivity ?? DateTime(0))
          .compareTo(a.lastActivity ?? DateTime(0));
    }

    List<Room> ofType(String type) => rooms
        .where((room) => room.roomType == type && _matches(room))
        .toList()
      ..sort(newestFirst);

    final support =
        rooms.where((room) => room.roomType == 'support').firstOrNull;
    final requests = _requests.where(_matches).toList();
    final direct = ofType('direct_agent');
    final groups = ofType('group');
    final searching = _query.isNotEmpty;
    final nothing = requests.isEmpty && direct.isEmpty && groups.isEmpty;

    return [
      if (support != null) _supportCard(support),
      TextField(
        onChanged: (value) => setState(() => _query = value.trim()),
        decoration: const InputDecoration(
            hintText: 'Search chats', prefixIcon: Icon(Icons.search)),
      ),
      const SizedBox(height: 8),
      if (requests.isNotEmpty) ...[
        SectionTitle('Requests (${requests.length})'),
        for (final room in requests) _requestRow(room),
      ],
      if (direct.isNotEmpty) ...[
        const SectionTitle('Chats'),
        for (final room in direct) _chatRow(room),
      ],
      if (!searching || groups.isNotEmpty) ...[
        Row(
          children: [
            const Expanded(child: SectionTitle('Groups')),
            TextButton(
                onPressed: _browseGroups, child: const Text('Browse')),
          ],
        ),
        for (final room in groups) _chatRow(room),
        if (groups.isEmpty)
          Panel(
            onTap: _browseGroups,
            child: const Row(
              children: [
                IconTile(Icons.group_add_outlined),
                SizedBox(width: 12),
                Expanded(
                  child: Text('You haven’t joined any groups.',
                      style: TextStyle(color: PlayerColors.muted)),
                ),
              ],
            ),
          ),
      ],
      if (searching && nothing)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text('No chats match “$_query”.',
              textAlign: TextAlign.center),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds as new messages change the unread counts.
    final rooms = context.watch<ChatProvider>().activeChats;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Community'),
        actions: [
          IconButton(
            tooltip: 'New message',
            icon: const Icon(Icons.edit_square),
            onPressed: _newMessage,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  StoriesRow(
                    api: widget.api,
                    username: widget.username,
                    picture: widget.picture,
                    groups: _stories,
                    onChanged: _load,
                  ),
                  const SizedBox(height: 12),
                  if (_error != null) ...[
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ] else
                    ..._sections(rooms),
                ],
              ),
            ),
    );
  }
}
