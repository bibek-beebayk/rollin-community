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
  DeskFilter _filter = DeskFilter.all;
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
        Wrap(
          spacing: 8,
          children: [
            for (final filter in DeskFilter.values)
              ChoiceChip(
                label: Text('${filter.label} '
                    '${widget.chats.where((c) => matchesFilter(c, filter, widget.myId)).length}'),
                selected: _filter == filter,
                selectedColor: AppTheme.primary,
                labelStyle: const TextStyle(color: Colors.white),
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Search by name or message',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Clear search',
                    onPressed: () => setState(_search.clear),
                  ),
          ),
        ),
        const SizedBox(height: 4),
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
    final urgent = chat.awaitingReply &&
        since != null &&
        DateTime.now().difference(since).inMinutes >= 5;
    final preview = chat.lastMessagePreview;
    final previewText = preview == null || preview.isEmpty
        ? 'No messages yet'
        : (chat.lastMessageSenderId == myId ? 'You: $preview' : preview);
    final type = chat.client?.userType;
    final details = [
      if (type == 'agent') 'Agent',
      if (chat.queueName != null) chat.queueName!,
    ].join(' · ');

    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      borderColor: urgent ? AppTheme.accent.withValues(alpha: 0.5) : null,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppTheme.primary,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: const TextStyle(color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(name,
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    if (since != null) ...[
                      if (chat.awaitingReply)
                        Icon(Icons.schedule,
                            size: 13,
                            color: urgent ? AppTheme.accent : Colors.white60),
                      const SizedBox(width: 3),
                      Text(
                        shortAge(since),
                        style: TextStyle(
                            fontSize: 12,
                            color: urgent ? AppTheme.accent : Colors.white60),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        previewText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, color: Colors.white70),
                      ),
                    ),
                    if (chat.unreadCount > 0)
                      Badge(
                        label: Text(chat.unreadCount > 99
                            ? '99+'
                            : '${chat.unreadCount}'),
                      ),
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(details,
                      style: const TextStyle(
                          fontSize: 11, color: Colors.white38)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
