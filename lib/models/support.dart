import '../utils/json_parse.dart';

/// What is waiting across all stations, from `/api/support-rooms/summary/`.
class SupportSummary {
  /// Chats that have no station. They are picked up when someone joins one.
  final int unroutedCount;
  final int waitingTotal;
  final DateTime? oldestWaiting;

  const SupportSummary(
      {this.unroutedCount = 0, this.waitingTotal = 0, this.oldestWaiting});

  factory SupportSummary.fromJson(Map<String, dynamic> json) => SupportSummary(
        unroutedCount: asInt(json['unrouted_count']),
        waitingTotal: asInt(json['waiting_total']),
        oldestWaiting: asDate(json['oldest_waiting_at']),
      );
}

/// One reward request in a member's history.
class MemberRequest {
  final String sourceLabel;
  final String statusLabel;
  final String status;
  final double amount;

  /// `usd` or `pts`.
  final String unit;
  final DateTime? createdAt;

  const MemberRequest({
    required this.sourceLabel,
    required this.statusLabel,
    required this.status,
    required this.amount,
    required this.unit,
    this.createdAt,
  });

  factory MemberRequest.fromJson(Map<String, dynamic> json) => MemberRequest(
        sourceLabel: asString(json['source_label'], 'Reward'),
        statusLabel: asString(json['status_label'], asString(json['status'])),
        status: asString(json['status']),
        amount: asDouble(json['amount']),
        unit: asString(json['unit'], 'usd'),
        createdAt: asDate(json['created_at']),
      );

  String get amountText => unit == 'pts'
      ? '${amount.round()} pts'
      : '\$${amount.toStringAsFixed(2)}';
}

/// Account details staff see beside a support chat.
class MemberDetail {
  final int id;
  final String username;
  final String email;
  final String userType;
  final bool isVerified;
  final bool isActive;
  final String? hiRollinUsername;
  final DateTime? joined;
  final DateTime? lastLogin;
  final int currentStreak;
  final int streakTarget;
  final double lifetimePaid;
  final int pendingRequests;
  final List<MemberRequest> recentRequests;
  final bool isTestUser;
  final bool emailOptIn;
  final double receivableBonus;
  final int paidRequests;
  final int approvedRequests;
  final int rejectedRequests;
  final double? hoursToApprove;

  const MemberDetail({
    required this.id,
    required this.username,
    required this.email,
    required this.userType,
    required this.isVerified,
    required this.isActive,
    this.hiRollinUsername,
    this.joined,
    this.lastLogin,
    this.currentStreak = 0,
    this.streakTarget = 0,
    this.lifetimePaid = 0,
    this.pendingRequests = 0,
    this.recentRequests = const [],
    this.isTestUser = false,
    this.emailOptIn = false,
    this.receivableBonus = 0,
    this.paidRequests = 0,
    this.approvedRequests = 0,
    this.rejectedRequests = 0,
    this.hoursToApprove,
  });

  factory MemberDetail.fromJson(Map<String, dynamic> json) {
    final streak = asMap(json['streak']);
    final rewards = asMap(json['rewards']);
    final counts = asMap(rewards['counts']);
    final hours = rewards['avg_hours_to_approve'];
    final hiRollin = asString(json['hi_rollin_username']);
    return MemberDetail(
      id: asInt(json['id']),
      username: asString(json['username']),
      email: asString(json['email']),
      userType: asString(json['user_type'], 'player'),
      isVerified: asBool(json['is_verified']),
      isActive: json['is_active'] != false,
      hiRollinUsername: hiRollin.isEmpty ? null : hiRollin,
      joined: asDate(json['date_joined']),
      lastLogin: asDate(json['last_login']),
      currentStreak: asInt(streak['current_streak']),
      streakTarget: asInt(streak['target_days']),
      lifetimePaid: asDouble(rewards['lifetime_paid']),
      pendingRequests: asInt(counts['pending']),
      isTestUser: asBool(json['is_test_user']),
      emailOptIn: asBool(json['email_marketing_opt_in']),
      receivableBonus: asDouble(streak['receivable_bonus']),
      paidRequests: asInt(counts['paid']),
      approvedRequests: asInt(counts['approved']),
      rejectedRequests: asInt(counts['rejected']),
      hoursToApprove: hours == null ? null : asDouble(hours),
      recentRequests: asList(json['recent_requests'], MemberRequest.fromJson),
    );
  }
}
