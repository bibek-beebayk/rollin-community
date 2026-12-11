import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../utils/notification_link.dart';
import 'info/announcement_screen.dart';
import 'info/announcements_screen.dart';
import 'posts/post_screen.dart';
import 'social/connections_screen.dart';

/// The page to open over Home for a notification, or null to stay on Home.
Widget? pageFor(
    ({PushScreen screen, int? id}) destination, ApiClient api, int myId) {
  final id = destination.id;
  return switch (destination.screen) {
    PushScreen.post when id != null =>
      PostScreen(api: api, myId: myId, postId: id),
    PushScreen.announcement when id != null =>
      AnnouncementScreen(api: api, id: id),
    PushScreen.announcements => AnnouncementsScreen(api: api),
    PushScreen.connections => ConnectionsScreen(api: api, myId: myId),
    _ => null,
  };
}
