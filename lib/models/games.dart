/// Games lobby data, plus the fixed descriptions the website shows for each
/// built-in game.
library;

import '../utils/json_parse.dart';

class Game {
  final String slug;
  final String name;
  final String description;
  final String? thumbnail;

  const Game({
    required this.slug,
    required this.name,
    this.description = '',
    this.thumbnail,
  });

  factory Game.fromJson(Map<String, dynamic> json) => Game(
        slug: asString(json['slug']),
        name: asString(json['name']),
        description: asString(json['description']),
        thumbnail: json['thumbnail']?.toString(),
      );
}

class PaidGame {
  final String slug;
  final String name;
  final String description;
  final String? thumbnail;
  final String downloadUrl;

  const PaidGame({
    required this.slug,
    required this.name,
    this.description = '',
    this.thumbnail,
    this.downloadUrl = '',
  });

  factory PaidGame.fromJson(Map<String, dynamic> json) => PaidGame(
        slug: asString(json['slug']),
        name: asString(json['name']),
        description: asString(json['description']).trim(),
        thumbnail: json['thumbnail']?.toString(),
        downloadUrl: asString(json['download_url']).trim(),
      );

  /// Only web links are opened.
  Uri? get safeDownloadUri {
    final uri = Uri.tryParse(downloadUrl);
    if (uri == null || uri.host.isEmpty) return null;
    return uri.scheme == 'https' || uri.scheme == 'http' ? uri : null;
  }
}

class RecentWin {
  final String username;
  final double multiplier;
  final DateTime? createdAt;

  const RecentWin(
      {required this.username, required this.multiplier, this.createdAt});

  factory RecentWin.fromJson(Map<String, dynamic> json) => RecentWin(
        username: asString(json['username']),
        multiplier: asDouble(json['multiplier']),
        createdAt: asDate(json['created_at']),
      );
}

/// The player's own recent rounds of one game.
class GameActivity {
  final int rounds;
  final DateTime? lastPlayed;
  final double? best;

  const GameActivity({required this.rounds, this.lastPlayed, this.best});

  factory GameActivity.fromHistory(String slug, dynamic history) {
    final rounds = asList(history, (m) => m);
    DateTime? last;
    double best = 0;
    for (final round in rounds) {
      final at = asDate(round['created_at']);
      if (at != null && (last == null || at.isAfter(last))) last = at;
      final double multiplier = switch (slug) {
        'slots' => asDouble(round['total_multiplier']),
        // Rounds that crashed or busted didn't win anything.
        'rocket' => round['status'] == 'cashed_out'
            ? asDouble(round['result_multiplier'])
            : 0,
        'hilo' =>
          round['status'] == 'cashed_out' ? asDouble(round['multiplier']) : 0,
        _ => asDouble(round['multiplier']),
      };
      if (multiplier > best) best = multiplier;
    }
    return GameActivity(
        rounds: rounds.length, lastPlayed: last, best: best > 0 ? best : null);
  }
}

class GameInfo {
  final String emoji;
  final String tag;
  final String rtp;
  final String maxWin;
  final String volatility;

  /// (title, description) pairs for "How it works".
  final List<(String, String)> steps;

  const GameInfo({
    required this.emoji,
    required this.tag,
    required this.rtp,
    required this.maxWin,
    required this.volatility,
    required this.steps,
  });
}

/// The games this app can run, keyed by slug.
const gameInfo = <String, GameInfo>{
  'plinko': GameInfo(
    emoji: '🔴',
    tag: 'Popular',
    rtp: 'Up to 98.5%',
    maxWin: '27x',
    volatility: 'Adjustable',
    steps: [
      (
        'Choose wager and risk',
        'Pick Classic or Free Drop mode, your wager, and risk level.'
      ),
      (
        'Drop the ball',
        'Release the ball, or aim your drop position in Free Drop.'
      ),
      (
        'Land on a multiplier',
        'The ball bounces through the pegs into a payout slot.'
      ),
    ],
  ),
  'slots': GameInfo(
    emoji: '🎰',
    tag: 'Popular',
    rtp: '95.71%',
    maxWin: '81x',
    volatility: 'Medium',
    steps: [
      ('Pick your bet', 'Choose how many Reward Points to play.'),
      ('Spin the reels', 'All three reels spin and settle into place.'),
      (
        'Match to win',
        'Matching symbols across the 5 paylines pay out instantly.'
      ),
    ],
  ),
  'rocket': GameInfo(
    emoji: '🚀',
    tag: 'New',
    rtp: '~96%',
    maxWin: '1000x',
    volatility: 'High',
    steps: [
      (
        'Place your bet',
        'Choose a wager and optionally set an auto cash-out target.'
      ),
      (
        'Watch it climb',
        'The multiplier rises continuously as the rocket launches.'
      ),
      ('Cash out in time', 'Cash out before the crash to lock in your win.'),
    ],
  ),
  'hilo': GameInfo(
    emoji: '🃏',
    tag: 'New',
    rtp: '~97%',
    maxWin: '100x',
    volatility: 'Medium',
    steps: [
      ('Place your bet', 'Pick your wager to deal the starting card.'),
      (
        'Guess higher or lower',
        'Each right call climbs your multiplier; equal cards push.'
      ),
      (
        'Cash out anytime',
        'Lock in your payout whenever you want before a wrong guess.'
      ),
    ],
  ),
};

/// `12.50x`
String formatMultiplier(num value) => '${value.toStringAsFixed(2)}x';
