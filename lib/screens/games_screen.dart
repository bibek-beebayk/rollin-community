import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api_client.dart';
import '../models/games.dart';
import '../models/home.dart';
import '../providers/auth_provider.dart';
import '../theme/player_theme.dart';
import '../utils/format.dart';
import '../utils/json_parse.dart';
import '../widgets/panels.dart';
import '../widgets/player_ui.dart';
import '../widgets/section.dart';
import '../widgets/user_avatar.dart';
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

  /// Artwork by game slug, for the recently played tiles.
  Map<String, String> _thumbnails = {};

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
    if (mounted) {
      setState(() => _thumbnails = {
            for (final game in games)
              if (mediaUrl(game.thumbnail) != null)
                game.slug: mediaUrl(game.thumbnail)!,
          });
    }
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
      appBar: AppBar(title: const Text('Games')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: StatTile(
                        icon: Icons.sports_esports_outlined,
                        value: formatPoints(total.roundsPlayed),
                        label: 'Rounds this week'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                        icon: Icons.emoji_events_outlined,
                        color: PlayerColors.gold,
                        value: formatPoints(total.totalWins),
                        label: 'Wins'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                        icon: Icons.trending_up,
                        color: Colors.greenAccent,
                        value: total.highestMultiplier == null
                            ? '-'
                            : formatMultiplier(total.highestMultiplier!),
                        label: 'Best multiplier'),
                  ),
                ],
              ),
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final game in games.take(3))
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: GameTile(
                              name: game.label,
                              detail:
                                  'Last played ${formatRelativeTime(game.playedAt, DateTime.now())}',
                              emoji: game.emoji,
                              image: _thumbnails[game.slug],
                              onTap: () => _play(game.slug),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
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
          Stack(
            children: [
              GameThumbnail(
                  url: game.thumbnail,
                  fallback: info?.emoji ?? '🎮',
                  width: double.infinity,
                  height: 170),
              if (info != null)
                Positioned(
                  left: 12,
                  top: 12,
                  child: TagPill(info.tag,
                      color: PlayerColors.gold,
                      textColor: PlayerColors.onGold),
                ),
              Positioned(
                right: 6,
                top: 6,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                      color: Colors.black45, shape: BoxShape.circle),
                  child: FavoriteButton(game.slug),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(game.name, style: displayStyle(context, 19)),
                if (info != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      TagPill('RTP ${info.rtp}'),
                      TagPill('Max ${info.maxWin}'),
                    ],
                  ),
                ],
                if (win != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Last win · ${describeWin(win)}',
                        style: const TextStyle(
                            color: Colors.greenAccent, fontSize: 12)),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: info == null
                          ? const FilledButton(
                              onPressed: null, child: Text('Coming soon'))
                          : GradientButton('Play',
                              onPressed: () => _play(game.slug)),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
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
                        style: TextStyle(color: PlayerColors.muted)),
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
      backgroundColor: Theme.of(context).colorScheme.surface,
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
