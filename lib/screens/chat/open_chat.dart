import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/room.dart';
import '../../providers/chat_provider.dart';
import '../chat_screen.dart';

/// Opens a conversation, and marks it closed again on the way back so new
/// messages count as unread.
Future<void> openChat(BuildContext context, Room room) async {
  final chats = context.read<ChatProvider>();
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(room: room)));
  if (chats.currentRoomId == room.id) chats.disconnectRoom(room.id);
}
