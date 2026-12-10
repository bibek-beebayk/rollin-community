import '../utils/json_parse.dart';

class StreakRedemption {
  final int id;

  /// `login_streak`, `scratch_bonus` or `win_bonus`.
  final String source;
  final double amount;
  final String hiRollinUsername;
  final String status;
  final String statusLabel;
  final String note;
  final String staffNote;
  final DateTime? createdAt;

  const StreakRedemption({
    required this.id,
    required this.source,
    required this.amount,
    required this.hiRollinUsername,
    required this.status,
    required this.statusLabel,
    required this.note,
    required this.staffNote,
    this.createdAt,
  });

  factory StreakRedemption.fromJson(Map<String, dynamic> json) =>
      StreakRedemption(
        id: asInt(json['id']),
        source: asString(json['source']),
        amount: asDouble(json['amount']),
        hiRollinUsername: asString(json['hi_rollin_username']),
        status: asString(json['status']),
        statusLabel: asString(json['status_label'], asString(json['status'])),
        note: asString(json['note']),
        staffNote: asString(json['staff_note']),
        createdAt: asDate(json['created_at']),
      );
}

class LoginStreak {
  final int currentStreak;
  final int targetDays;
  final int daysRemaining;
  final double rewardAmount;
  final double receivableBonus;
  final bool rewardAvailable;
  final DateTime? lastLoginDate;
  final StreakRedemption? activeRedemption;
  final StreakRedemption? lastRedemption;

  const LoginStreak({
    required this.currentStreak,
    required this.targetDays,
    required this.daysRemaining,
    required this.rewardAmount,
    required this.receivableBonus,
    required this.rewardAvailable,
    this.lastLoginDate,
    this.activeRedemption,
    this.lastRedemption,
  });

  factory LoginStreak.fromJson(Map<String, dynamic> json) {
    StreakRedemption? redemption(String key) => json[key] == null
        ? null
        : StreakRedemption.fromJson(asMap(json[key]));

    return LoginStreak(
      currentStreak: asInt(json['current_streak']),
      targetDays: asInt(json['target_days']),
      daysRemaining: asInt(json['days_remaining']),
      rewardAmount: asDouble(json['reward_amount']),
      receivableBonus: asDouble(json['receivable_bonus']),
      rewardAvailable: asBool(json['reward_available']),
      lastLoginDate: asDate(json['last_login_date']),
      activeRedemption: redemption('active_redemption_request'),
      lastRedemption: redemption('last_redemption_request'),
    );
  }
}
