import '../utils/json_parse.dart';

/// A row in the staff member list, from `/api/auth/users/`.
class Member {
  final int id;
  final String username;
  final String displayName;
  final String email;
  final String userType;
  final bool isActive;
  final bool isVerified;
  final bool isTestUser;
  final DateTime? joined;
  final DateTime? lastLogin;

  const Member({
    required this.id,
    required this.username,
    required this.displayName,
    required this.email,
    required this.userType,
    this.isActive = true,
    this.isVerified = false,
    this.isTestUser = false,
    this.joined,
    this.lastLogin,
  });

  factory Member.fromJson(Map<String, dynamic> json) => Member(
        id: asInt(json['id']),
        username: asString(json['username']),
        displayName:
            asString(json['display_name'], asString(json['username'])),
        email: asString(json['email']),
        userType: asString(json['user_type'], 'player'),
        isActive: json['is_active'] != false,
        isVerified: asBool(json['is_verified']),
        isTestUser: asBool(json['is_test_user']),
        joined: asDate(json['date_joined']),
        lastLogin: asDate(json['last_login']),
      );
}

class MemberPage {
  final List<Member> results;

  /// How many match the filters.
  final int count;
  final bool hasMore;

  const MemberPage(
      {required this.results, required this.count, required this.hasMore});

  factory MemberPage.fromJson(Map<String, dynamic> json) {
    final meta = asMap(json['meta']);
    return MemberPage(
      results: asList(json['results'], Member.fromJson),
      count: asInt(meta['filtered_count']),
      hasMore: asBool(meta['has_more']),
    );
  }
}

/// An internal note about a member, seen only by staff.
class StaffNote {
  final String author;
  final String body;
  final DateTime? createdAt;

  const StaffNote({required this.author, required this.body, this.createdAt});

  factory StaffNote.fromJson(Map<String, dynamic> json) => StaffNote(
        author: asString(json['author_username'], 'System'),
        body: asString(json['body']),
        createdAt: asDate(json['created_at']),
      );
}

/// Some actions arrive as codes such as `station_joined`.
String _readable(String action) {
  if (!action.contains('_')) return action;
  final words = action.replaceAll('_', ' ');
  return '${words[0].toUpperCase()}${words.substring(1)}';
}

/// One line of the staff action history.
class AuditEntry {
  final String actor;
  final String action;
  final String target;
  final String detail;
  final DateTime? createdAt;

  const AuditEntry({
    required this.actor,
    required this.action,
    required this.target,
    this.detail = '',
    this.createdAt,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
        actor: asString(json['actor_username'], 'System'),
        action:
            _readable(asString(json['action_label'], asString(json['action']))),
        target: asString(json['target_label']),
        detail: asString(json['detail']),
        createdAt: asDate(json['created_at']),
      );
}
