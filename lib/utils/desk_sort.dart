/// Filtering and ordering of the staff chat list. Mirrors the website
/// (chat-frontend/src/lib/deskSort.ts).
library;

import '../models/room.dart';

enum DeskFilter {
  all('All'),
  mine('Mine'),
  unanswered('Unanswered');

  final String label;
  const DeskFilter(this.label);
}

enum DeskSort {
  longestWaiting('Longest waiting'),
  newestActivity('Newest activity'),
  unreadFirst('Unread first'),
  mineFirst('Mine first'),
  unclaimedFirst('Unclaimed first'),
  byStation('By station');

  final String label;
  const DeskSort(this.label);
}

/// "Mine" includes chats nobody has claimed yet.
bool matchesFilter(Room room, DeskFilter filter, int myId) => switch (filter) {
      DeskFilter.all => true,
      DeskFilter.mine => room.handlerId == null || room.handlerId == myId,
      DeskFilter.unanswered => room.awaitingReply,
    };

List<Room> deskChats(
  List<Room> rooms, {
  required int myId,
  DeskFilter filter = DeskFilter.all,
  DeskSort sort = DeskSort.longestWaiting,
  String search = '',
  int? stationId,
  List<int> stationOrder = const [],
}) {
  final query = search.trim().toLowerCase();
  final result = rooms.where((room) {
    if (stationId != null && room.queue != stationId) return false;
    if (!matchesFilter(room, filter, myId)) return false;
    if (query.isEmpty) return true;
    return room.displayName.toLowerCase().contains(query) ||
        (room.lastMessagePreview ?? '').toLowerCase().contains(query);
  }).toList();

  int millis(DateTime? time) => time?.millisecondsSinceEpoch ?? 0;
  int activity(Room r) => millis(r.lastActivity ?? r.createdAt);

  // Chats awaiting a reply come first, oldest wait on top.
  int byWait(Room a, Room b) {
    if (a.awaitingReply != b.awaitingReply) return a.awaitingReply ? -1 : 1;
    final difference = a.awaitingReply
        ? millis(a.waitingSince ?? a.lastActivity ?? a.createdAt) -
            millis(b.waitingSince ?? b.lastActivity ?? b.createdAt)
        : activity(b) - activity(a);
    return difference != 0 ? difference : b.id - a.id;
  }

  int handlerRank(Room r) =>
      r.handlerId == null ? 1 : (r.handlerId == myId ? 0 : 2);

  int stationRank(Room r) {
    final index = r.queue == null ? -1 : stationOrder.indexOf(r.queue!);
    return index < 0 ? stationOrder.length : index;
  }

  int compare(Room a, Room b) {
    final first = switch (sort) {
      DeskSort.longestWaiting => 0,
      DeskSort.newestActivity => activity(b) - activity(a),
      DeskSort.unreadFirst =>
        (a.unreadCount > 0 ? 0 : 1) - (b.unreadCount > 0 ? 0 : 1),
      DeskSort.mineFirst => handlerRank(a) - handlerRank(b),
      DeskSort.unclaimedFirst =>
        (a.handlerId == null ? 0 : 1) - (b.handlerId == null ? 0 : 1),
      DeskSort.byStation => stationRank(a) != stationRank(b)
          ? stationRank(a) - stationRank(b)
          : (a.queueName ?? '').compareTo(b.queueName ?? ''),
    };
    return first != 0 ? first : byWait(a, b);
  }

  result.sort(compare);
  return result;
}

/// A short age such as `4m`, `2h` or `3d`.
String shortAge(DateTime since, [DateTime? now]) {
  final age = (now ?? DateTime.now()).difference(since);
  if (age.inMinutes < 1) return 'now';
  if (age.inMinutes < 60) return '${age.inMinutes}m';
  if (age.inHours < 24) return '${age.inHours}h';
  return '${age.inDays}d';
}
