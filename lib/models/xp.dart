import '../utils/json_parse.dart';

class PendingLevelUp {
  final String rank;
  final String rankLabel;
  final int? bonusRp;

  const PendingLevelUp(
      {required this.rank, required this.rankLabel, this.bonusRp});

  factory PendingLevelUp.fromJson(Map<String, dynamic> json) => PendingLevelUp(
        rank: asString(json['rank']),
        rankLabel: asString(json['rank_label']),
        bonusRp: asIntOrNull(json['bonus_rp']),
      );
}

class XpStatus {
  final int totalXp;
  final String rank;
  final String rankLabel;
  final String? rankBadgeUrl;
  final int rankMinXp;
  final String? nextRank;
  final int? nextRankXp;
  final int xpToNextRank;
  final double rankProgressPercent;
  final int globalRank;
  final int? subLevel;
  final String? subLevelLabel;
  final double? subLevelProgressPercent;
  final PendingLevelUp? pendingLevelUp;

  const XpStatus({
    required this.totalXp,
    required this.rank,
    required this.rankLabel,
    this.rankBadgeUrl,
    required this.rankMinXp,
    this.nextRank,
    this.nextRankXp,
    required this.xpToNextRank,
    required this.rankProgressPercent,
    required this.globalRank,
    this.subLevel,
    this.subLevelLabel,
    this.subLevelProgressPercent,
    this.pendingLevelUp,
  });

  factory XpStatus.fromJson(Map<String, dynamic> json) => XpStatus(
        totalXp: asInt(json['total_xp']),
        rank: asString(json['rank']),
        rankLabel: asString(json['rank_label']),
        rankBadgeUrl: json['rank_badge_url']?.toString(),
        rankMinXp: asInt(json['rank_min_xp']),
        nextRank: json['next_rank']?.toString(),
        nextRankXp: asIntOrNull(json['next_rank_xp']),
        xpToNextRank: asInt(json['xp_to_next_rank']),
        rankProgressPercent: asDouble(json['rank_progress_percent']),
        globalRank: asInt(json['global_rank']),
        subLevel: asIntOrNull(json['sub_level']),
        subLevelLabel: json['sub_level_label']?.toString(),
        subLevelProgressPercent: json['sub_level_progress_percent'] == null
            ? null
            : asDouble(json['sub_level_progress_percent']),
        pendingLevelUp: json['pending_level_up'] == null
            ? null
            : PendingLevelUp.fromJson(asMap(json['pending_level_up'])),
      );
}

/// One challenge tile from `/api/xp/daily-progress/`.
class ChallengeProgress {
  final String slug;
  final String label;
  final String description;
  final String icon;
  final String actionUrl;
  final int xpValue;
  final int targetCount;
  final int currentCount;
  final bool completed;

  /// `daily`, `weekly` or `event`.
  final String period;
  final DateTime? resetsAt;

  const ChallengeProgress({
    required this.slug,
    required this.label,
    required this.description,
    required this.icon,
    required this.actionUrl,
    required this.xpValue,
    required this.targetCount,
    required this.currentCount,
    required this.completed,
    required this.period,
    this.resetsAt,
  });

  factory ChallengeProgress.fromJson(Map<String, dynamic> json) =>
      ChallengeProgress(
        slug: asString(json['slug']),
        label: asString(json['label']),
        description: asString(json['description']),
        icon: asString(json['icon']),
        actionUrl: asString(json['action_url']),
        xpValue: asInt(json['xp_value']),
        targetCount: asInt(json['target_count']),
        currentCount: asInt(json['current_count']),
        completed: asBool(json['completed']),
        period: asString(json['challenge_period'], 'daily'),
        resetsAt: asDate(json['resets_at']),
      );
}

class Achievement {
  final String slug;
  final String label;
  final String description;
  final String icon;
  final bool unlocked;
  final DateTime? earnedAt;

  const Achievement({
    required this.slug,
    required this.label,
    required this.description,
    required this.icon,
    required this.unlocked,
    this.earnedAt,
  });

  factory Achievement.fromJson(Map<String, dynamic> json) => Achievement(
        slug: asString(json['slug']),
        label: asString(json['label']),
        description: asString(json['description']),
        icon: asString(json['icon']),
        unlocked: asBool(json['unlocked']),
        earnedAt: asDate(json['earned_at']),
      );
}

class RankTier {
  final String slug;
  final String label;
  final int minXp;
  final int? maxXp;
  final int? rankUpBonusRp;
  final String tagline;
  final String? badgeUrl;
  final bool isCurrent;
  final bool isUnlocked;

  const RankTier({
    required this.slug,
    required this.label,
    required this.minXp,
    this.maxXp,
    this.rankUpBonusRp,
    required this.tagline,
    this.badgeUrl,
    required this.isCurrent,
    required this.isUnlocked,
  });

  factory RankTier.fromJson(Map<String, dynamic> json) => RankTier(
        slug: asString(json['slug']),
        label: asString(json['label']),
        minXp: asInt(json['min_xp']),
        maxXp: asIntOrNull(json['max_xp']),
        rankUpBonusRp: asIntOrNull(json['rank_up_bonus_rp']),
        tagline: asString(json['tagline']),
        badgeUrl: json['badge_url']?.toString(),
        isCurrent: asBool(json['is_current']),
        isUnlocked: asBool(json['is_unlocked']),
      );
}
