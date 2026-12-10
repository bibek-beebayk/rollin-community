import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/games.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import '../../widgets/section.dart';
import 'game_cards.dart';
import 'game_routes.dart';

class GameDetailsScreen extends StatefulWidget {
  final ApiClient api;
  final Game game;
  final List<Game> allGames;
  final String? username;

  const GameDetailsScreen({
    super.key,
    required this.api,
    required this.game,
    this.allGames = const [],
    this.username,
  });

  @override
  State<GameDetailsScreen> createState() => _GameDetailsScreenState();
}

class _GameDetailsScreenState extends State<GameDetailsScreen> {
  int _generation = 0;
  bool _showAllWins = false;

  Game get game => widget.game;

  Future<dynamic> _data(String path) async =>
      unwrapData(await widget.api.get(path));

  Future<void> _play() async {
    final screen = gameScreen(game.slug, widget.api);
    if (screen == null) return;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() => _generation++);
  }

  @override
  Widget build(BuildContext context) {
    final info = gameInfo[game.slug];
    final more =
        widget.allGames.where((g) => g.slug != game.slug).take(3).toList();
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(game.name), actions: [
        FavoriteButton(game.slug),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50)),
            onPressed: info == null ? null : _play,
            icon: const Icon(Icons.play_arrow),
            label: Text(info == null ? 'Coming soon' : 'Play ${game.name}'),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: GameThumbnail(
                  url: game.thumbnail,
                  fallback: info?.emoji ?? '🎮',
                  height: 180),
            ),
            const SizedBox(height: 12),
            if (game.description.isNotEmpty) Text(game.description),
            if (info != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  Chip(label: Text(info.tag)),
                  Chip(label: Text('Max ${info.maxWin}')),
                  Chip(label: Text('RTP ${info.rtp}')),
                  Chip(label: Text('${info.volatility} volatility')),
                ],
              ),
              const SectionTitle('How it works'),
              for (var i = 0; i < info.steps.length; i++)
                Panel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text(info.steps[i].$1),
                    subtitle: Text(info.steps[i].$2),
                  ),
                ),
              const SectionTitle('Your activity'),
              Section<GameActivity>(
                name: 'your activity',
                generation: _generation,
                load: () async => GameActivity.fromHistory(
                    game.slug, await _data('/api/${game.slug}/history/')),
                builder: (context, activity, _) => Panel(
                  child: activity.rounds == 0
                      ? const Text(
                          'Play your first round to see your activity here.')
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (activity.lastPlayed != null)
                              Text(
                                  'Last played ${formatRelativeTime(activity.lastPlayed!, DateTime.now())}'),
                            Text('Recent rounds: ${activity.rounds}'),
                            Text(
                                'Best: ${activity.best == null ? '-' : formatMultiplier(activity.best!)}'),
                          ],
                        ),
                ),
              ),
              const SectionTitle('Recent wins'),
              Section<List<RecentWin>>(
                name: 'recent wins',
                generation: _generation,
                load: () async => asList(
                    await _data('/api/games/${game.slug}/recent-wins/'),
                    RecentWin.fromJson),
                builder: (context, wins, _) => _wins(wins),
              ),
            ],
            if (more.isNotEmpty) ...[
              const SectionTitle('More games'),
              for (final other in more)
                Panel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Text(gameInfo[other.slug]?.emoji ?? '🎮',
                        style: const TextStyle(fontSize: 26)),
                    title: Text(other.name),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) => GameDetailsScreen(
                          api: widget.api,
                          game: other,
                          allGames: widget.allGames,
                          username: widget.username,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _wins(List<RecentWin> wins) {
    if (wins.isEmpty) {
      return const Panel(child: Text('No recent wins yet - be the first!'));
    }
    final biggest =
        wins.map((w) => w.multiplier).reduce((a, b) => a > b ? a : b);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Biggest win ${formatMultiplier(biggest)}',
              style: const TextStyle(
                  color: AppTheme.accent, fontWeight: FontWeight.bold)),
          for (final win in _showAllWins ? wins : wins.take(6))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                win.username == widget.username
                    ? '${describeWin(win)}  (you)'
                    : describeWin(win),
              ),
            ),
          if (wins.length > 6)
            TextButton(
              onPressed: () => setState(() => _showAllWins = !_showAllWins),
              child: Text(_showAllWins
                  ? 'Show fewer wins'
                  : 'Show all wins (${wins.length})'),
            ),
        ],
      ),
    );
  }
}
