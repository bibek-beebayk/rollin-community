import 'package:flutter/foundation.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';

/// Ends a staff shift and signs out: frees the stations they hold so players
/// aren't left queued for someone who has gone, then closes the live
/// connections.
Future<void> signOutStaff(AuthProvider auth, ChatProvider chat) async {
  final myId = auth.user?.id;
  if (myId != null) {
    for (final station in List.of(chat.supportStations)) {
      if (station.staff?.id != myId) continue;
      try {
        await chat.leaveStation(auth.apiClient, station.id);
      } catch (e) {
        debugPrint('Error leaving station ${station.name}: $e');
      }
    }
  }
  await auth.logout();
  chat.disconnect();
  chat.disconnectNotifications();
}
