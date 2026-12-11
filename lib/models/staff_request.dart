import '../utils/json_parse.dart';

/// A player's redemption request, from `/api/rewards/requests/`.
class StaffRequest {
  /// Unique across both kinds, e.g. `streak-4` or `points-4`.
  final String key;

  /// `streak` or `points`. Decides which endpoint reviews it.
  final String kind;
  final int id;

  /// `login_streak`, `scratch_bonus`, `win_bonus` or `points`.
  final String source;
  final String sourceLabel;

  /// `pending`, `approved`, `completed` or `rejected`.
  final String status;
  final String statusLabel;
  final double amount;

  /// `usd` or `pts`.
  final String unit;
  final int userId;
  final String username;
  final String email;
  final String hiRollinUsername;
  final String note;
  final String staffNote;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final DateTime? completedAt;
  final DateTime? createdAt;

  /// Login streak requests only: the days that earned the bonus.
  final List<DateTime> loginDays;
  final int targetDays;
  final bool consecutive;

  /// Points requests only.
  final int? pointsAmount;
  final String rewardDescription;
  final String? conversionRate;

  const StaffRequest({
    required this.key,
    required this.kind,
    required this.id,
    required this.source,
    required this.sourceLabel,
    required this.status,
    required this.statusLabel,
    required this.amount,
    required this.unit,
    required this.userId,
    required this.username,
    required this.email,
    this.hiRollinUsername = '',
    this.note = '',
    this.staffNote = '',
    this.reviewedBy,
    this.reviewedAt,
    this.completedAt,
    this.createdAt,
    this.loginDays = const [],
    this.targetDays = 7,
    this.consecutive = false,
    this.pointsAmount,
    this.rewardDescription = '',
    this.conversionRate,
  });

  factory StaffRequest.fromJson(Map<String, dynamic> json) {
    final user = asMap(json['user']);
    final detail = asMap(json['detail']);
    final verification = asMap(json['verification_summary']);
    final entries = detail['verification_entries'];
    final reviewer = asString(json['reviewed_by']);
    final rate = asString(detail['conversion_rate_snapshot']);
    return StaffRequest(
      key: asString(json['key']),
      kind: asString(json['kind']),
      id: asInt(json['id']),
      source: asString(json['source']),
      sourceLabel: asString(json['source_label'], 'Reward'),
      status: asString(json['status']),
      statusLabel: asString(json['status_label'], asString(json['status'])),
      amount: asDouble(json['amount']),
      unit: asString(json['unit'], 'usd'),
      userId: asInt(user['id']),
      username: asString(user['username']),
      email: asString(user['email']),
      hiRollinUsername: asString(json['hi_rollin_username']),
      note: asString(json['note']),
      staffNote: asString(json['staff_note']),
      reviewedBy: reviewer.isEmpty ? null : reviewer,
      reviewedAt: asDate(json['reviewed_at']),
      completedAt: asDate(json['completed_at']),
      createdAt: asDate(json['created_at']),
      loginDays: [
        if (entries is List)
          for (final entry in entries)
            if (asDate(asMap(entry)['login_date']) case final day?) day,
      ],
      targetDays: asInt(verification['target_days'], 7),
      consecutive: asBool(verification['is_consecutive']),
      pointsAmount: asIntOrNull(detail['points_amount']),
      rewardDescription: asString(detail['reward_description']),
      conversionRate: rate.isEmpty ? null : rate,
    );
  }

  String get amountText => unit == 'pts'
      ? '${amount.round()} pts'
      : '\$${amount.toStringAsFixed(2)}';

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
}

/// Totals across all requests, whatever the list is filtered to.
class RequestCounts {
  final int pending;
  final int approved;
  final double amountAwaiting;

  /// Requests needing action, per source.
  final Map<String, int> bySource;

  const RequestCounts({
    this.pending = 0,
    this.approved = 0,
    this.amountAwaiting = 0,
    this.bySource = const {},
  });

  factory RequestCounts.fromJson(Map<String, dynamic> json) => RequestCounts(
        pending: asInt(json['pending']),
        approved: asInt(json['approved']),
        amountAwaiting: asDouble(json['amount_awaiting']),
        bySource: asMap(json['by_source'])
            .map((key, value) => MapEntry(key, asInt(value))),
      );

  int get needsAction => pending + approved;
}

class RequestPage {
  final List<StaffRequest> results;
  final RequestCounts counts;
  final int? nextOffset;
  final DateTime? oldestWaiting;

  const RequestPage({
    required this.results,
    required this.counts,
    this.nextOffset,
    this.oldestWaiting,
  });

  factory RequestPage.fromJson(Map<String, dynamic> json) => RequestPage(
        results: asList(json['results'], StaffRequest.fromJson),
        counts: RequestCounts.fromJson(asMap(json['counts'])),
        nextOffset: asIntOrNull(json['next_offset']),
        oldestWaiting: asDate(json['oldest_needs_action_at']),
      );
}
