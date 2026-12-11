import 'user.dart';

class Room {
  final int id;
  final String name;
  final String roomType;
  final String slug;
  final String? description;
  final int onlineCount;
  final bool isPrivate;
  // For support rooms
  final User? staff;
  final bool isActive;
  final int? queue; // ID of the support queue/room this chat belongs to
  final String? queueName;
  final bool canSwitchStation;
  final User? counterpart;
  final User? groupAdmin;
  final String? groupDescription;
  final int groupMemberCount;
  final bool userIsGroupAdmin;
  final DateTime? lastActivity;
  final int? lastMessageSenderId;
  final String? lastMessagePreview;

  /// `incoming` or `outgoing` while this is a message request.
  final String? requestDirection;

  /// Support chat only: your place in line, and whether staff are around.
  final int? queuePosition;
  final bool staffOnline;
  final bool counterpartOnline;

  // Staff support desk: the player in a chat, and who is handling it.
  final User? client;
  final int? handlerId;
  final bool awaitingReply;
  final DateTime? waitingSince;
  final DateTime? createdAt;

  // Staff support desk: set on stations only.
  final int waitingChats;
  final int openChats;
  final bool isInactive;
  final DateTime? staffSince;
  final DateTime? staffLastSeen;
  int unreadCount;

  Room({
    required this.id,
    required this.name,
    this.roomType = 'support',
    required this.slug,
    this.description,
    this.onlineCount = 0,
    this.isPrivate = false,
    this.staff,
    this.isActive = false,
    this.queue,
    this.queueName,
    this.canSwitchStation = false,
    this.counterpart,
    this.groupAdmin,
    this.groupDescription,
    this.groupMemberCount = 0,
    this.userIsGroupAdmin = false,
    this.lastActivity,
    this.lastMessageSenderId,
    this.lastMessagePreview,
    this.requestDirection,
    this.queuePosition,
    this.staffOnline = false,
    this.counterpartOnline = false,
    this.client,
    this.handlerId,
    this.awaitingReply = false,
    this.waitingSince,
    this.createdAt,
    this.waitingChats = 0,
    this.openChats = 0,
    this.isInactive = false,
    this.staffSince,
    this.staffLastSeen,
    this.unreadCount = 0,
  });

  /// The player's name for a support chat, otherwise the room name without
  /// its `chat_` prefix.
  String get displayName {
    final clientName = client?.username;
    if (clientName != null && clientName.isNotEmpty) return clientName;
    final bare = name.replaceFirst(RegExp(r'^chat__?'), '');
    return bare.isEmpty ? name : bare[0].toUpperCase() + bare.substring(1);
  }

  factory Room.fromJson(Map<String, dynamic> json) {
    // DEBUG: Print raw JSON to find the correct "online" field
    // debugPrint('ROOM JSON: $json');

    return Room(
      id: json['id'] ?? 0,
      name: json['name'] ?? 'Unknown Room',
      roomType: json['room_type'] ?? 'support',
      slug: json['slug'] ?? '',
      description: json['description'],
      onlineCount: json['online_count'] ?? 0,
      isPrivate: json['is_private'] ?? false,
      staff: json['staff'] != null ? User.fromJson(json['staff']) : null,
      isActive: json['is_active'] ?? false,
      queue: json['queue'],
      queueName: json['queue_name'],
      canSwitchStation: json['can_switch_station'] ?? false,
      counterpart: json['counterpart'] != null
          ? User.fromJson(json['counterpart'])
          : null,
      groupAdmin: json['group_admin'] != null
          ? User.fromJson(json['group_admin'])
          : null,
      groupDescription: json['group_description'],
      groupMemberCount: json['group_member_count'] ?? 0,
      userIsGroupAdmin: json['user_is_group_admin'] ?? false,
      lastActivity: json['last_activity'] != null
          ? DateTime.tryParse(json['last_activity'])
          : null,
      lastMessageSenderId: json['last_message_sender_id'],
      lastMessagePreview: json['last_message_preview']?.toString(),
      requestDirection: json['message_request_direction']?.toString(),
      queuePosition: json['queue_position'] is int ? json['queue_position'] : null,
      staffOnline:
          json['is_staff_online'] == true || json['current_handler'] != null,
      counterpartOnline: json['counterpart'] is Map &&
          json['counterpart']['presence_status'] == 'ONLINE',
      client: json['client'] is Map<String, dynamic>
          ? User.fromJson(json['client'])
          : null,
      handlerId: json['current_handler'] is Map
          ? json['current_handler']['id'] as int?
          : null,
      awaitingReply: json['awaiting_reply'] == true,
      waitingSince: _date(json['waiting_since']),
      createdAt: _date(json['created_at']),
      waitingChats: json['waiting_chats'] is int ? json['waiting_chats'] : 0,
      openChats: json['open_chats'] is int ? json['open_chats'] : 0,
      isInactive: json['is_inactive'] == true,
      staffSince: _date(json['staff_since']),
      staffLastSeen: _date(json['staff_last_seen']),
      unreadCount: json['unread_count'] ?? 0,
    );
  }

  static DateTime? _date(dynamic value) =>
      value == null ? null : DateTime.tryParse(value.toString());

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'room_type': roomType,
      'slug': slug,
      'description': description,
      'online_count': onlineCount,
      'is_private': isPrivate,
      'staff': staff?.toJson(),
      'is_active': isActive,
      'queue_name': queueName,
      'can_switch_station': canSwitchStation,
      'counterpart': counterpart?.toJson(),
      'group_admin': groupAdmin?.toJson(),
      'group_description': groupDescription,
      'group_member_count': groupMemberCount,
      'user_is_group_admin': userIsGroupAdmin,
      'last_activity': lastActivity?.toIso8601String(),
      'last_message_sender_id': lastMessageSenderId,
    };
  }
}
