import '../utils/json_parse.dart';

class LeaderboardEntry {
  final int rank;
  final int userId;
  final String username;
  final String? avatarUrl;
  final String tierSlug;
  final String tierLabel;
  final double score;
  final String? game;
  final DateTime? achievedAt;

  const LeaderboardEntry({
    required this.rank,
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.tierSlug,
    required this.tierLabel,
    required this.score,
    this.game,
    this.achievedAt,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        rank: asInt(json['rank']),
        userId: asInt(json['user_id']),
        username: asString(json['username']),
        avatarUrl: json['avatar']?.toString(),
        tierSlug: asString(json['tier_slug']),
        tierLabel: asString(json['tier_label']),
        score: asDouble(json['score']),
        game: json['game']?.toString(),
        achievedAt: asDate(json['achieved_at']),
      );
}

class Leaderboard {
  final List<LeaderboardEntry> entries;
  final int total;
  final DateTime? resetsAt;

  /// The caller's own entry; null when unranked.
  final LeaderboardEntry? myEntry;

  /// How far the caller is from the player above.
  final double? gapToNext;

  /// False for accounts that can't be ranked.
  final bool eligible;

  const Leaderboard({
    required this.entries,
    required this.total,
    this.resetsAt,
    this.myEntry,
    this.gapToNext,
    required this.eligible,
  });

  factory Leaderboard.fromJson(Map<String, dynamic> json) {
    final me = asMap(json['me']);
    return Leaderboard(
      entries: asList(json['entries'], LeaderboardEntry.fromJson),
      total: asInt(json['total']),
      resetsAt: asDate(json['resets_at']),
      myEntry: me['entry'] == null
          ? null
          : LeaderboardEntry.fromJson(asMap(me['entry'])),
      gapToNext:
          me['gap_to_next'] == null ? null : asDouble(me['gap_to_next']),
      eligible: json['me'] != null,
    );
  }
}
