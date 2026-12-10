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
