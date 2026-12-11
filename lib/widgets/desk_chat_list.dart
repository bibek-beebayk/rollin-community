import 'package:flutter/material.dart';
import '../models/room.dart';
import '../theme/app_theme.dart';
import '../utils/desk_sort.dart';
import 'panels.dart';

/// The support desk's scrolling body: [header], then the chat list with its
/// filters, search, station and sort controls. Only the rows on screen are
/// built, as there can be hundreds of chats.
class DeskChatList extends StatefulWidget {
  final Widget? header;

  /// False hides the list and its controls, leaving just [header].
  final bool showChats;
  final List<Room> chats;

  /// Stations you can narrow the list to, in server order.
  final List<Room> stations;
  final int myId;
  final void Function(Room chat) onOpen;

  const DeskChatList({
    super.key,
    this.header,
    this.showChats = true,
    required this.chats,
    required this.stations,
    required this.myId,
    required this.onOpen,
  });

  @override
  State<DeskChatList> createState() => _DeskChatListState();
}

class _DeskChatListState extends State<DeskChatList> {
  final _search = TextEditingController();
  DeskFilter _filter = DeskFilter.unanswered;
  bool _searching = false;
  DeskSort _sort = DeskSort.longestWaiting;
  int? _stationId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myStations =
        widget.stations.where((s) => s.staff?.id == widget.myId).toList();
    // Forget a station filter once you no longer hold that station.
    final stationId =
        myStations.any((s) => s.id == _stationId) ? _stationId : null;
    final visible = deskChats(
      widget.chats,
      myId: widget.myId,
      filter: _filter,
      sort: _sort,
      search: _search.text,
      stationId: stationId,
      stationOrder: [for (final s in widget.stations) s.id],
    );

    final controls = [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                children: [
                  for (final filter in const [
                    DeskFilter.unanswered,
                    DeskFilter.mine,
                    DeskFilter.all,
                  ])
                    ChoiceChip(
                      label: Text('${filter.label} '
                          '${widget.chats.where((c) => matchesFilter(c, filter, widget.myId)).length}'),
                      selected: _filter == filter,
                      selectedColor: AppTheme.primary,
                      labelStyle: const TextStyle(color: Colors.white),
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      side: const BorderSide(color: Color(0xFF3A3952)),
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(_searching ? Icons.close : Icons.search),
              tooltip: _searching ? 'Close search' : 'Search chats',
              onPressed: () => setState(() {
                _searching = !_searching;
                _search.clear();
              }),
            ),
          ],
        ),
        if (_searching)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search by name or message',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
        Row(
          children: [
            if (myStations.length > 1)
              Expanded(
                child: _Menu<int>(
                  icon: Icons.hub,
                  label: stationId == null
                      ? 'All stations'
                      : myStations.firstWhere((s) => s.id == stationId).name,
                  // 0 stands for all stations: menus ignore a null choice.
                  options: [
                    (0, 'All stations'),
                    for (final s in myStations) (s.id, s.name),
                  ],
                  onSelected: (id) =>
                      setState(() => _stationId = id == 0 ? null : id),
                ),
              )
            else
              const Spacer(),
            _Menu<DeskSort>(
              icon: Icons.sort,
              label: _sort.label,
              options: [for (final s in DeskSort.values) (s, s.label)],
              onSelected: (sort) => setState(() => _sort = sort),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (visible.isEmpty)
          Panel(
            child: Text(
              widget.chats.isEmpty
                  ? 'No active chats yet. Pull down to refresh.'
                  : 'No chats match these filters.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60),
            ),
          ),
    ];
    final top = [
      if (widget.header != null) widget.header!,
      if (widget.showChats) ...controls,
    ];

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: top.length + (widget.showChats ? visible.length : 0),
      itemBuilder: (context, index) {
        if (index < top.length) return top[index];
        final i = index - top.length;
        final chat = visible[i];
        final tile = DeskChatTile(
          chat: chat,
          myId: widget.myId,
          onTap: () => widget.onOpen(chat),
        );
        final startsStation = _sort == DeskSort.byStation &&
            (i == 0 || chat.queue != visible[i - 1].queue);
        if (!startsStation) return tile;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [SectionTitle(chat.queueName ?? 'No station'), tile],
        );
      },
    );
  }
}

class _Menu<T> extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<(T, String)> options;
  final void Function(T value) onSelected;

  const _Menu({
    required this.icon,
    required this.label,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
        color: AppTheme.surface,
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final (value, text) in options)
            PopupMenuItem<T>(value: value, child: Text(text)),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: Colors.white70),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13)),
              ),
              const Icon(Icons.arrow_drop_down, color: Colors.white70),
            ],
          ),
        ),
      );
}

/// One chat: who, what they said, and how long they have waited.
class DeskChatTile extends StatelessWidget {
  final Room chat;
  final int myId;
  final VoidCallback onTap;

  const DeskChatTile({
    super.key,
    required this.chat,
    required this.myId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = chat.displayName;
    final since = chat.awaitingReply
        ? chat.waitingSince ?? chat.lastActivity
        : chat.lastActivity;
    final preview = chat.lastMessagePreview;
    final previewText = preview == null || preview.isEmpty
        ? 'No messages yet'
        : (chat.lastMessageSenderId == myId ? 'You: $preview' : preview);
    final station = [
      if (chat.client?.userType == 'agent') 'Agent',
      chat.queueName ?? 'No station',
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFF24233A))),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 23,
              backgroundColor: const Color(0xFF3B2A5C),
              child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          previewText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, color: Colors.white60),
                        ),
                      ),
                      if (chat.unreadCount > 0) ...[
                        const SizedBox(width: 6),
                        Badge(
                          label: Text(chat.unreadCount > 99
                              ? '99+'
                              : '${chat.unreadCount}'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (since != null)
                    chat.awaitingReply
                        ? _WaitPill(since)
                        : Text(shortAge(since),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white60)),
                  const SizedBox(height: 6),
                  Text(station,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11, color: Colors.white54)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How long someone has waited: green under an hour, gold under a day, then
/// red.
class _WaitPill extends StatelessWidget {
  final DateTime since;

  const _WaitPill(this.since);

  @override
  Widget build(BuildContext context) {
    final waited = DateTime.now().difference(since);
    final (ink, fill) = waited.inHours < 1
        ? (const Color(0xFF8CF0BC), const Color(0xFF1F3A30))
        : waited.inDays < 1
            ? (const Color(0xFFFFE680), const Color(0xFF332B14))
            : (const Color(0xFFFFB0B0), const Color(0xFF43202A));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration:
          BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8)),
      child: Text(shortAge(since),
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: ink)),
    );
  }
}
