/// Reads the chat room a push notification points at.
///
/// The backend sends `room_id` in the data payload. Older payloads only carry a
/// link, either `/chat?room_id=12` or `/chat/12`.
int? roomIdFromPushData(Map<String, dynamic> data) {
  final direct = int.tryParse(data['room_id']?.toString() ?? '');
  if (direct != null) return direct;

  final link = data['link']?.toString() ?? '';
  final match = RegExp(r'/chat(?:/|\?(?:[^#]*&)?room_id=)(\d+)').firstMatch(link);
  return match == null ? null : int.tryParse(match.group(1)!);
}

enum PushScreen { chat, post, announcement, announcements, connections, home }

/// Which screen a tapped notification should open, and the id it is about.
({PushScreen screen, int? id}) pushDestination(Map<String, dynamic> data) {
  final room = roomIdFromPushData(data);
  if (room != null) return (screen: PushScreen.chat, id: room);

  final link = data['link']?.toString() ?? '';
  // A payload with no link at all is an old chat notification.
  if (link.isEmpty) return (screen: PushScreen.chat, id: null);

  final parts = Uri.tryParse(link)?.pathSegments ?? const <String>[];
  final section = parts.isEmpty ? '' : parts.first;
  final id = parts.length > 1 ? int.tryParse(parts[1]) : null;

  return switch (section) {
    'chat' => (screen: PushScreen.chat, id: null),
    'posts' when id != null => (screen: PushScreen.post, id: id),
    'announcements' when id != null => (screen: PushScreen.announcement, id: id),
    'announcements' => (screen: PushScreen.announcements, id: null),
    'connections' => (screen: PushScreen.connections, id: null),
    _ => (screen: PushScreen.home, id: null),
  };
}
