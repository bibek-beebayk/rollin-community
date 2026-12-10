import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api_client.dart';
import '../models/games.dart';
import '../models/home.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/json_parse.dart';
import '../widgets/panels.dart';
import '../widgets/section.dart';
import 'games/favorites.dart';
import 'games/game_cards.dart';
import 'games/game_details_screen.dart';
import 'games/game_routes.dart';

/// The Games tab.
class GamesScreen extends StatelessWidget {
  /// Opens the chat tab, for help with paid games.
  final VoidCallback? onContactSupport;

  const GamesScreen({super.key, this.onContactSupport});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return GamesView(
      api: auth.apiClient,
      username: auth.user?.username,
      onContactSupport: onContactSupport,
    );
  }
}

enum _Filter {
  all('All'),
  popular('Popular'),
  isNew('New'),
  favorites('Favorites');

  final String label;
  const _Filter(this.label);
}

class GamesView extends StatefulWidget {
  final ApiClient api;
  final String? username;
  final VoidCallback? onContactSupport;

  const GamesView({
    super.key,
    required this.api,
    this.username,
    this.onContactSupport,
  });

  @override
  State<GamesView> createState() => _GamesViewState();
}

class _GamesViewState extends State<GamesView> {
  int _generation = 0;
  _Filter _filter = _Filter.all;

  /// The newest win of each game, filled in after the games load.
  Map<String, RecentWin> _lastWins = {};

  @override
  void initState() {
    super.initState();
    FavoriteGames.load();
  }

  Future<dynamic> _data(String path) async =>
      unwrapData(await widget.api.get(path));

  Future<void> _refresh() async => setState(() => _generation++);

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _refresh();
  }

  void _play(String slug) {
    final screen = gameScreen(slug, widget.api);
    if (screen != null) _open(screen);
  }

  Future<List<Game>> _loadGames() async {
    final games = asList(await _data('/api/games/'), Game.fromJson);
    _loadLastWins(games);
    return games;
  }

  Future<void> _loadLastWins(List<Game> games) async {
    final wins = <String, RecentWin>{};
    await Future.wait(games.map((game) async {
      try {
        // The server sends them newest first.
        final list = asList(
            await _data('/api/games/${game.slug}/recent-wins/'),
            RecentWin.fromJson);
        if (list.isNotEmpty) wins[game.slug] = list.first;
      } catch (e) {
        debugPrint('No recent wins for ${game.slug}: $e');
      }
    }));
    if (mounted) setState(() => _lastWins = wins);
  }

  /// One game's history failing shouldn't hide the others.
  Future<List<RecentGame>> _loadRecent() async {
    var failures = 0;
    Future<dynamic> history(String slug) =>
        _data('/api/$slug/history/').catchError((Object _) {
          failures++;
          return null;
        });
    final results = await Future.wait(
        [history('plinko'), history('slots'), history('rocket'), history('hilo')]);
    if (failures == results.length) throw Exception('history unavailable');
    return recentGames(results[0], results[1], results[2], results[3]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Games')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          // The bottom space keeps the last card above the navigation bar.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _week(),
              _continuePlaying(),
              Wrap(
                spacing: 8,
                children: [
                  for (final filter in _Filter.values)
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Section<List<Game>>(
                name: 'games',
                generation: _generation,
                load: _loadGames,
                builder: (context, games, _) => ValueListenableBuilder(
                  valueListenable: FavoriteGames.slugs,
                  builder: (context, favorites, _) =>
                      _gameList(games, favorites),
                ),
              ),
              _paidGames(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _week() => Section<PlayerStats>(
        name: 'your week',
        generation: _generation,
        load: () async => PlayerStats.fromJson(
            asMap(await _data('/api/games/stats/?range=week'))),
        builder: (context, stats, _) {
          final total = stats.total;
          Widget tile(String label, String value) => Expanded(
                child: Column(
                  children: [
                    Text(value,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    Text(label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 12)),
                  ],
                ),
              );
          return Panel(
            child: Row(
              children: [
                tile('Rounds this week', formatPoints(total.roundsPlayed)),
                tile('Wins', formatPoints(total.totalWins)),
                tile(
                    'Best multiplier',
                    total.highestMultiplier == null
                        ? '-'
                        : formatMultiplier(total.highestMultiplier!)),
              ],
            ),
          );
        },
      );

  Widget _continuePlaying() => Section<List<RecentGame>>(
        name: 'recent games',
        generation: _generation,
        load: _loadRecent,
        builder: (context, games, _) => games.isEmpty
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Continue playing'),
                  for (final game in games.take(3))
                    Panel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: Text(game.emoji,
                            style: const TextStyle(fontSize: 26)),
                        title: Text(game.label),
                        subtitle: Text(
                            'Last played ${formatRelativeTime(game.playedAt, DateTime.now())}'),
                        trailing: const Icon(Icons.play_arrow),
                        onTap: () => _play(game.slug),
                      ),
                    ),
                ],
              ),
      );

  Widget _gameList(List<Game> games, Set<String> favorites) {
    final shown = games
        .where((game) => switch (_filter) {
              _Filter.all => true,
              _Filter.popular => gameInfo[game.slug]?.tag == 'Popular',
              _Filter.isNew => gameInfo[game.slug]?.tag == 'New',
              _Filter.favorites => favorites.contains(game.slug),
            })
        .toList();
    if (shown.isEmpty) {
      return Panel(
        child: Text(games.isEmpty
            ? 'No games are available right now. Check back soon.'
            : _filter == _Filter.favorites
                ? 'No favorites yet.'
                : 'No games match this filter.'),
      );
    }
    return Column(
      children: [for (final game in shown) _gameCard(game, games)],
    );
  }

  Widget _gameCard(Game game, List<Game> all) {
    final info = gameInfo[game.slug];
    final win = _lastWins[game.slug];
    void details() => _open(GameDetailsScreen(
          api: widget.api,
          game: game,
          allGames: all,
          username: widget.username,
        ));
    return Panel(
      padding: EdgeInsets.zero,
      onTap: details,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GameThumbnail(
              url: game.thumbnail,
              fallback: info?.emoji ?? '🎮',
              width: double.infinity,
              height: 150),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(game.name,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold)),
                    ),
                    FavoriteButton(game.slug),
                  ],
                ),
                if (info != null)
                  Text(
                      '${info.tag} · RTP ${info.rtp} · Max ${info.maxWin}',
                      style: const TextStyle(
                          color: AppTheme.textSecondary, fontSize: 12)),
                if (win != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Last win · ${describeWin(win)}',
                        style: const TextStyle(
                            color: Colors.greenAccent, fontSize: 12)),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed:
                          info == null ? null : () => _play(game.slug),
                      child: Text(info == null ? 'Coming soon' : 'Play'),
                    ),
                    TextButton(
                        onPressed: details, child: const Text('Details')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paidGames() => Section<List<PaidGame>>(
        name: 'paid games',
        generation: _generation,
        load: () async =>
            asList(await _data('/api/games/paid/'), PaidGame.fromJson),
        builder: (context, games, _) => games.isEmpty
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Paid games'),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                        'Tap a game to get its download link or ask our support team for help.',
                        style: TextStyle(color: AppTheme.textSecondary)),
                  ),
                  for (final game in games)
                    Panel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: GameThumbnail(
                              url: game.thumbnail,
                              fallback: _initials(game.name),
                              width: 48,
                              height: 48),
                        ),
                        title: Text(game.name),
                        trailing: const Icon(Icons.download_outlined),
                        onTap: () => _showPaidGame(game),
                      ),
                    ),
                ],
              ),
      );

  String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    final letters = words.length > 1
        ? '${words[0][0]}${words[1][0]}'
        : words[0].substring(0, words[0].length.clamp(0, 2));
    return letters.toUpperCase();
  }

  void _showPaidGame(PaidGame game) {
    final download = game.safeDownloadUri;
    final support = widget.onContactSupport;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(game.name,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              if (game.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(game.description),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: download == null
                    ? null
                    : () => launchUrl(download,
                        mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.download),
                label: Text(download == null
                    ? 'Download coming soon'
                    : 'Download'),
              ),
              if (support != null)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    support();
                  },
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: const Text('Contact support'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
