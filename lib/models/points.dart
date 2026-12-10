import '../utils/json_parse.dart';

class PointsRedemption {
  final int id;
  final int pointsAmount;
  final String rewardDescription;
  final String status;
  final String statusLabel;
  final String note;
  final String staffNote;
  final DateTime? createdAt;

  const PointsRedemption({
    required this.id,
    required this.pointsAmount,
    required this.rewardDescription,
    required this.status,
    required this.statusLabel,
    required this.note,
    required this.staffNote,
    this.createdAt,
  });

  factory PointsRedemption.fromJson(Map<String, dynamic> json) =>
      PointsRedemption(
        id: asInt(json['id']),
        pointsAmount: asInt(json['points_amount']),
        rewardDescription: asString(json['reward_description']),
        status: asString(json['status']),
        statusLabel: asString(json['status_label'], asString(json['status'])),
        note: asString(json['note']),
        staffNote: asString(json['staff_note']),
        createdAt: asDate(json['created_at']),
      );
}

class PointsBalance {
  final double balance;
  final int lifetimeEarned;
  final PointsRedemption? activeRedemption;

  const PointsBalance({
    required this.balance,
    required this.lifetimeEarned,
    this.activeRedemption,
  });

  factory PointsBalance.fromJson(Map<String, dynamic> json) => PointsBalance(
        balance: asDouble(json['balance']),
        lifetimeEarned: asInt(json['lifetime_earned']),
        activeRedemption: json['active_redemption_request'] == null
            ? null
            : PointsRedemption.fromJson(
                asMap(json['active_redemption_request'])),
      );
}

class PointsEarnAction {
  final String slug;
  final String label;
  final String description;
  final int pointsValue;

  const PointsEarnAction({
    required this.slug,
    required this.label,
    required this.description,
    required this.pointsValue,
  });

  factory PointsEarnAction.fromJson(Map<String, dynamic> json) =>
      PointsEarnAction(
        slug: asString(json['slug']),
        label: asString(json['label']),
        description: asString(json['description']),
        pointsValue: asInt(json['points_value']),
      );
}

class PointsInfo {
  final int minRedemptionPoints;
  final double rpToCreditRate;
  final List<PointsEarnAction> earnActions;

  const PointsInfo({
    required this.minRedemptionPoints,
    required this.rpToCreditRate,
    required this.earnActions,
  });

  factory PointsInfo.fromJson(Map<String, dynamic> json) => PointsInfo(
        minRedemptionPoints: asInt(json['min_redemption_points']),
        rpToCreditRate: asDouble(json['rp_to_credit_rate']),
        earnActions: asList(json['earn_actions'], PointsEarnAction.fromJson),
      );
}

class PointsLedgerEntry {
  final int id;
  final String entryType;
  final double delta;
  final double balanceAfter;
  final String? actionLabel;
  final String note;

  /// `metadata.game` for game rounds.
  final String? game;

  /// `metadata.action_slug` for earned actions.
  final String? actionSlug;
  final DateTime? createdAt;

  const PointsLedgerEntry({
    required this.id,
    required this.entryType,
    required this.delta,
    required this.balanceAfter,
    this.actionLabel,
    required this.note,
    this.game,
    this.actionSlug,
    this.createdAt,
  });

  factory PointsLedgerEntry.fromJson(Map<String, dynamic> json) =>
      PointsLedgerEntry(
        id: asInt(json['id']),
        entryType: asString(json['entry_type']),
        delta: asDouble(json['delta']),
        balanceAfter: asDouble(json['balance_after']),
        actionLabel: json['action'] is Map
            ? asMap(json['action'])['label']?.toString()
            : null,
        note: asString(json['note']),
        game: asMap(json['metadata'])['game']?.toString(),
        actionSlug: asMap(json['metadata'])['action_slug']?.toString(),
        createdAt: asDate(json['created_at']),
      );
}

class PointsLedgerPage {
  final List<PointsLedgerEntry> entries;
  final bool hasMore;
  final int totalCount;

  const PointsLedgerPage({
    required this.entries,
    required this.hasMore,
    required this.totalCount,
  });

  factory PointsLedgerPage.fromJson(Map<String, dynamic> json) {
    final meta = asMap(json['meta']);
    return PointsLedgerPage(
      entries: asList(json['results'], PointsLedgerEntry.fromJson),
      hasMore: asBool(meta['has_more']),
      totalCount: asInt(meta['count']),
    );
  }
}
