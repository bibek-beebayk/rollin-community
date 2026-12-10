/// Data shown on the player home and profile screens.
library;

import '../utils/json_parse.dart';

class GameStats {
  final int roundsPlayed;
  final int totalWins;
  final double? highestMultiplier;

  const GameStats({
    required this.roundsPlayed,
    required this.totalWins,
    this.highestMultiplier,
  });

  factory GameStats.fromJson(Map<String, dynamic> json) => GameStats(
        roundsPlayed: asInt(json['rounds_played']),
        totalWins: asInt(json['total_wins']),
        highestMultiplier: json['highest_multiplier'] == null
            ? null
            : asDouble(json['highest_multiplier']),
      );

  /// Percentage of rounds won, or null before any round is played.
  int? get winRate =>
      roundsPlayed > 0 ? (totalWins / roundsPlayed * 100).round() : null;
}

class PlayerStats {
  final GameStats total;

  /// Keyed by game slug.
  final Map<String, GameStats> games;

  const PlayerStats({required this.total, required this.games});

  factory PlayerStats.fromJson(Map<String, dynamic> json) => PlayerStats(
        total: GameStats.fromJson(json),
        games: asMap(json['games'])
            .map((slug, g) => MapEntry(slug, GameStats.fromJson(asMap(g)))),
      );
}

class ActivityItem {
  final String actorName;
  final String? actorAvatar;
  final String action;
  final DateTime? createdAt;

  const ActivityItem({
    required this.actorName,
    this.actorAvatar,
    required this.action,
    this.createdAt,
  });

  factory ActivityItem.fromJson(Map<String, dynamic> json) {
    final actor = asMap(json['actor']);
    return ActivityItem(
      actorName: asString(actor['username'], 'Community'),
      actorAvatar: actor['avatar']?.toString(),
      action: asString(json['action']),
      createdAt: asDate(json['created_at']),
    );
  }
}

class OnlineFriend {
  final String username;
  final String? avatar;
  final bool idle;

  const OnlineFriend(
      {required this.username, this.avatar, required this.idle});
}

/// Accepted connections who are online (or idle), online first.
List<OnlineFriend> onlineFriends(dynamic connections, int myId) {
  final friends = <OnlineFriend>[];
  for (final c in asList(connections, (m) => m)) {
    if (c['status'] != 'accepted') continue;
    final requester = asMap(c['requester']);
    final other = asInt(requester['id']) == myId
        ? asMap(c['receiver'])
        : requester;
    final presence = other['presence_status'];
    if (presence != 'ONLINE' && presence != 'IDLE') continue;
    friends.add(OnlineFriend(
      username: asString(other['username']),
      avatar: (other['profile_thumbnail'] ??
              other['avatar'] ??
              other['profile_picture'])
          ?.toString(),
      idle: presence == 'IDLE',
    ));
  }
  friends.sort((a, b) => (a.idle ? 1 : 0) - (b.idle ? 1 : 0));
  return friends;
}

class RecentGame {
  final String label;
  final String emoji;

  final String slug;
  final DateTime playedAt;

  const RecentGame({
    required this.label,
    required this.emoji,
    required this.slug,
    required this.playedAt,
  });
}

/// The last time each game (and Plinko mode) was played, newest first.
List<RecentGame> recentGames(dynamic plinkoRounds, dynamic slotsRounds,
    [dynamic rocketRounds, dynamic hiloRounds]) {
  final latest = <String, RecentGame>{};
  void add(String key, RecentGame game) {
    final existing = latest[key];
    if (existing == null || game.playedAt.isAfter(existing.playedAt)) {
      latest[key] = game;
    }
  }

  for (final round in asList(plinkoRounds, (m) => m)) {
    final playedAt = asDate(round['created_at']);
    if (playedAt == null) continue;
    final mode = asString(round['mode'], 'classic');
    add(
      'plinko-$mode',
      RecentGame(
        label: mode == 'free_drop' ? 'Plinko: Free Drop' : 'Plinko',
        emoji: '🎯',
        slug: 'plinko',
        playedAt: playedAt,
      ),
    );
  }
  for (final round in asList(slotsRounds, (m) => m)) {
    final playedAt = asDate(round['created_at']);
    if (playedAt == null) continue;
    add(
      'slots',
      RecentGame(
        label: 'Rollin 3x3',
        emoji: '🎰',
        slug: 'slots',
        playedAt: playedAt,
      ),
    );
  }
  for (final (slug, label, emoji, rounds) in [
    ('rocket', 'Rollin Rocket', '🚀', rocketRounds),
    ('hilo', 'Rollin Hi-Lo', '🃏', hiloRounds),
  ]) {
    for (final round in asList(rounds, (m) => m)) {
      final playedAt = asDate(round['created_at']);
      if (playedAt == null) continue;
      add(
        slug,
        RecentGame(
            label: label, emoji: emoji, slug: slug, playedAt: playedAt),
      );
    }
  }
  return latest.values.toList()
    ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
}

class IntroVideo {
  final int revision;
  final String title;
  final int durationSeconds;
  final String videoUrl;
  final String? posterUrl;

  const IntroVideo({
    required this.revision,
    required this.title,
    required this.durationSeconds,
    required this.videoUrl,
    this.posterUrl,
  });

  /// Returns null when no video is configured. Prefers the portrait cut.
  static IntroVideo? fromJson(Map<String, dynamic> json) {
    var source = asMap(json['portrait']);
    if (source['video'] == null) source = asMap(json['landscape']);
    if (json['revision'] == null || source['video'] == null) return null;
    return IntroVideo(
      revision: asInt(json['revision']),
      title: asString(json['title'], 'Rollin intro'),
      durationSeconds: asInt(json['duration_seconds']),
      videoUrl: source['video'].toString(),
      posterUrl: source['poster']?.toString(),
    );
  }
}
