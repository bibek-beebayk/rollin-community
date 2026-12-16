import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../api/api_client.dart';
import '../../models/event.dart';
import '../../models/games.dart';
import '../../models/home.dart';
import '../../models/points.dart';
import '../../models/post.dart';
import '../../models/streak.dart';
import '../../models/user.dart';
import '../../models/xp.dart';
import '../../providers/auth_provider.dart';
import '../../services/event_service.dart';
import '../../services/notification_service.dart';
import '../../services/points_service.dart';
import '../../services/post_service.dart';
import '../../services/streak_service.dart';
import '../../services/xp_service.dart';
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../utils/json_parse.dart';
import '../../widgets/home_announcements.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import '../../widgets/rank_badge.dart';
import '../../widgets/section.dart';
import '../../widgets/user_avatar.dart';
import '../change_password_screen.dart';
import '../games/game_routes.dart';
import '../main_screen.dart' show MainTab;
import '../posts/post_screen.dart';
import '../rewards/challenges_screen.dart';
import '../rewards/levels_screen.dart';
import '../rewards/rewards_screen.dart';
import '../rewards/streak_card.dart';
import '../social/connections_screen.dart';
import 'intro_video_card.dart';

const _playNowUrl = 'https://play.hi-rollin.online/';

Future<void> _openExternal(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

class PlayerHomeScreen extends StatefulWidget {
  final ValueChanged<MainTab> onOpenTab;

  const PlayerHomeScreen({super.key, required this.onOpenTab});

  @override
  State<PlayerHomeScreen> createState() => _PlayerHomeScreenState();
}

class _PlayerHomeScreenState extends State<PlayerHomeScreen> {
  @override
  void initState() {
    super.initState();
    // Asks for notification permission and registers the device.
    NotificationService.initialize(context.read<AuthProvider>().apiClient);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    if (user == null) return const SizedBox.shrink();
    return PlayerHomeView(
        user: user, api: auth.apiClient, onOpenTab: widget.onOpenTab);
  }
}

class PlayerHomeView extends StatefulWidget {
  final User user;
  final ApiClient api;
  final ValueChanged<MainTab> onOpenTab;

  const PlayerHomeView({
    super.key,
    required this.user,
    required this.api,
    required this.onOpenTab,
  });

  @override
  State<PlayerHomeView> createState() => _PlayerHomeViewState();
}

class _PlayerHomeViewState extends State<PlayerHomeView> {
  int _generation = 0;

  /// Filled in by their sections, for the header and the welcome card.
  double? _balance;
  RecentGame? _latestGame;

  ApiClient get _api => widget.api;

  Future<void> _refresh() async => setState(() => _generation++);

  /// Opens a page, then refreshes in case it changed anything shown here.
  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _refresh();
  }

  Future<dynamic> _data(String path) async =>
      unwrapData(await _api.get(path));

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return Scaffold(
      appBar: _header(user),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Cards bring their own 12px gap below.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IntroVideoCard(api: _api, userId: user.id),
              if (!user.hasUsablePassword) _passwordNotice(),
              HomeAnnouncements(api: _api, generation: _generation),
              _hero(user),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _rank()),
                    const SizedBox(width: 12),
                    Expanded(child: _points()),
                  ],
                ),
              ),
              _streak(),
              _mission(),
              _continuePlaying(),
              _highlights(),
              _pulse(),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _header(User user) {
    final balance = _balance;
    return AppBar(
      titleSpacing: 16,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/rollin_logo.png', height: 40),
        ],
      ),
      actions: [
        if (balance != null)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: PointsPill(
              formatPoints(balance),
              onTap: () => _open(RewardsScreen(api: _api)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: GestureDetector(
            onTap: () => widget.onOpenTab(MainTab.profile),
            child: Semantics(
              button: true,
              label: 'Your profile',
              child: UserAvatar(
                  name: user.username, image: user.avatar, radius: 17),
            ),
          ),
        ),
      ],
    );
  }

  Widget _passwordNotice() => Panel(
        borderColor: Colors.orangeAccent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Set up your password',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
                'You signed in with Google. Add a password so you can also log in with your username or email.'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => _open(const ChangePasswordScreen()),
              child: const Text('Set password'),
            ),
          ],
        ),
      );

  Widget _hero(User user) {
    final latest = _latestGame;
    return HeroCard(
      title: 'Welcome back, ${user.username}. Ready to roll?',
      subtitle: 'Compete, climb and win big this season.',
      actions: [
        GoldButton(
          'Play now',
          large: true,
          icon: Icons.arrow_forward,
          onPressed: () => _openExternal(_playNowUrl),
        ),
        if (latest != null)
          GlassButton('Continue ${latest.label}',
              onPressed: () => _openGame(latest.slug)),
      ],
    );
  }

  void _openGame(String slug) {
    final screen = gameScreen(slug, _api);
    if (screen != null) _open(screen);
  }

  Widget _rank() => Section<XpStatus>(
        name: 'your rank',
        generation: _generation,
        load: XpService(_api).getStatus,
        builder: (context, xp, _) => Panel(
          onTap: () => _open(LevelsScreen(api: _api)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ProgressRing(
                value: xp.rankProgressPercent / 100,
                size: 128,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RankBadge(
                        rank: xp.rank, badgeUrl: xp.rankBadgeUrl, size: 34),
                    Text(xp.rankLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: displayStyle(context, 15)),
                    Text(
                      xp.nextRankXp == null
                          ? '${formatPoints(xp.totalXp)} XP'
                          : '${formatPoints(xp.totalXp)} / ${formatPoints(xp.nextRankXp!)}',
                      style: const TextStyle(
                          fontSize: 10, color: PlayerColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  children: xp.nextRank == null
                      ? const [TextSpan(text: 'Top rank reached')]
                      : [
                          TextSpan(
                            text: '${formatPoints(xp.xpToNextRank)} XP',
                            style: const TextStyle(
                                color: PlayerColors.gold,
                                fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' to next rank'),
                        ],
                ),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 12, color: PlayerColors.muted),
              ),
            ],
          ),
        ),
      );

  Widget _streak() {
    final service = StreakService(_api);
    return Section<LoginStreak>(
      name: 'your login streak',
      generation: _generation,
      load: service.getStreak,
      builder: (context, streak, reload) =>
          StreakCard(streak: streak, service: service, onChanged: reload),
    );
  }

  Future<PointsBalance> _loadPoints() async {
    final points = await PointsService(_api).getBalance();
    if (mounted) setState(() => _balance = points.balance);
    return points;
  }

  Widget _points() => Section<PointsBalance>(
        name: 'your Reward Points',
        generation: _generation,
        load: _loadPoints,
        builder: (context, points, _) => Panel(
          borderColor: PlayerColors.gold.withValues(alpha: 0.35),
          onTap: () => _open(RewardsScreen(api: _api)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  IconTile(Icons.star_outline, color: PlayerColors.gold),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Reward Points',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${formatPoints(points.balance)} RP',
                      style: displayStyle(context, 28,
                          color: PlayerColors.gold)),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: GoldButton('Redeem',
                    onPressed: () => _open(RewardsScreen(api: _api))),
              ),
            ],
          ),
        ),
      );

  Widget _mission() => Section<List<ChallengeProgress>>(
        name: "today's mission",
        generation: _generation,
        load: XpService(_api).getDailyProgress,
        builder: (context, items, _) {
          if (items.isEmpty) {
            return const Panel(
                child: Text('No missions configured right now.'));
          }
          final done = items.where((c) => c.completed).length;
          final next = nextChallenges(items).firstOrNull;
          final others =
              items.where((c) => c.slug != next?.slug).take(3).toList();
          void openAll() => _open(ChallengesScreen(api: _api));
          return Panel(
            onTap: openAll,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProgressRing(
                      value: next == null
                          ? 1
                          : next.targetCount > 0
                              ? next.currentCount / next.targetCount
                              : 0,
                      size: 80,
                      stroke: 7,
                      child: next == null
                          ? const Icon(Icons.emoji_events,
                              color: PlayerColors.gold)
                          : Padding(
                              padding: const EdgeInsets.all(10),
                              child: FittedBox(
                                child: Text(
                                    '${next.currentCount}/${next.targetCount}',
                                    style: displayStyle(context, 16)),
                              ),
                            ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Today's mission · $done of ${items.length} done",
                              style: const TextStyle(
                                  fontSize: 12, color: PlayerColors.muted)),
                          const SizedBox(height: 4),
                          Text(next?.label ?? 'All missions complete!',
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                          if (next != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text('+${next.xpValue} XP',
                                      style: displayStyle(context, 15,
                                          color: PlayerColors.gold)),
                                ),
                                GradientButton('Start', onPressed: openAll),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (others.isNotEmpty)
                  const Divider(height: 26, color: PlayerColors.border),
                for (final item in others)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Text(item.icon.isEmpty ? '🎯' : item.icon),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(item.label,
                                style: const TextStyle(fontSize: 13))),
                        item.completed
                            ? const Text('✓ Completed',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.greenAccent))
                            : Text('${item.currentCount}/${item.targetCount}',
                                style: const TextStyle(
                                    fontSize: 12, color: PlayerColors.muted)),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      );

  /// One game's history failing shouldn't hide the other's.
  Future<List<RecentGame>> _loadRecentGames() async {
    var failures = 0;
    Future<dynamic> history(String path) =>
        _data(path).catchError((Object _) {
          failures++;
          return null;
        });
    final results = await Future.wait([
      history('/api/plinko/history/'),
      history('/api/slots/history/'),
      history('/api/rocket/history/'),
      history('/api/hilo/history/'),
    ]);
    if (failures == results.length) {
      throw Exception('game history unavailable');
    }
    return recentGames(results[0], results[1], results[2], results[3]);
  }

  Future<(List<RecentGame>, Map<String, String>)> _loadContinue() async {
    // Artwork is a bonus: without it the tiles use a plain gradient.
    final artwork = _data('/api/games/')
        .then((data) => {
              for (final game in asList(data, Game.fromJson))
                if (mediaUrl(game.thumbnail) != null)
                  game.slug: mediaUrl(game.thumbnail)!,
            })
        .catchError((Object _) => <String, String>{});
    final games = await _loadRecentGames();
    final thumbnails = await artwork;
    if (mounted) setState(() => _latestGame = games.firstOrNull);
    return (games, thumbnails);
  }

  Widget _continuePlaying() => Section<(List<RecentGame>, Map<String, String>)>(
        name: 'recent games',
        generation: _generation,
        load: _loadContinue,
        builder: (context, data, _) {
          final (games, thumbnails) = data;
          return Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardHeading('Continue playing',
                    action: 'All games',
                    onAction: () => widget.onOpenTab(MainTab.games)),
                if (games.isEmpty)
                  const Text('Start playing to see your recent games here.',
                      style: TextStyle(color: PlayerColors.muted))
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final game in games.take(2))
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: GameTile(
                              name: game.label,
                              detail:
                                  'Last played ${formatRelativeTime(game.playedAt, DateTime.now())}',
                              emoji: game.emoji,
                              image: thumbnails[game.slug],
                              onTap: () => _openGame(game.slug),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      );

  /// Pinned posts, or the newest ones when nothing is pinned.
  Future<List<Post>> _loadHighlights() async {
    final service = PostService(_api);
    final pinned = await service.getLatestPosts();
    final posts = pinned.isNotEmpty ? pinned : await service.getFeedPosts();
    return posts.take(3).toList();
  }

  Widget _highlights() => Section<List<Post>>(
        name: 'community posts',
        generation: _generation,
        load: _loadHighlights,
        builder: (context, posts, _) => Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardHeading('Community highlights',
                  action: 'View full feed',
                  onAction: () => widget.onOpenTab(MainTab.posts)),
              if (posts.isEmpty)
                const Text('No community posts yet.',
                    style: TextStyle(color: PlayerColors.muted)),
              for (final post in posts) _postRow(post),
            ],
          ),
        ),
      );

  Widget _postRow(Post post) {
    final image = mediaUrl(post.image);
    final excerpt = post.content
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: PlayerColors.raised,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(
              PostScreen(api: _api, myId: widget.user.id, postId: post.id)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (image != null)
                Image.network(
                  image,
                  height: 140,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(post.title.isEmpty ? 'Community post' : post.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (excerpt.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, color: PlayerColors.muted)),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      '${post.author?.username ?? 'Community'} · ${DateFormat('MMM d').format(post.createdAt.toLocal())}',
                      style: const TextStyle(
                          color: PlayerColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pulse() => Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CardHeading('Community pulse'),
            _events(),
            const SizedBox(height: 12),
            _friends(),
            const Divider(height: 28, color: PlayerColors.border),
            _activity(),
          ],
        ),
      );

  Widget _events() => Section<List<Event>>(
        name: 'events',
        generation: _generation,
        load: EventService(_api).getActiveEvents,
        builder: (context, events, _) => PulseRow(
          icon: Icons.calendar_today_outlined,
          title: 'Events',
          subtitle: events.isEmpty
              ? 'None scheduled yet'
              : events
                  .take(3)
                  .map((e) => e.startDate == null
                      ? e.title
                      : '${e.title} · ${DateFormat('MMM d').format(e.startDate!.toLocal())}')
                  .join('\n'),
        ),
      );

  Widget _friends() => Section<List<OnlineFriend>>(
        name: 'friends',
        generation: _generation,
        load: () async => onlineFriends(
            await _data('/api/social/connections/'), widget.user.id),
        builder: (context, friends, _) => PulseRow(
          icon: Icons.group_outlined,
          title: 'Friends online',
          subtitle: friends.isEmpty
              ? 'No one right now'
              : '${friends.length} online',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final friend in friends.take(3))
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: UserAvatar(
                      name: friend.username, image: friend.avatar, radius: 13),
                ),
              const SizedBox(width: 4),
              OutlinedButton(
                onPressed: () => _open(
                    ConnectionsScreen(api: _api, myId: widget.user.id)),
                child: const Text('Find friends'),
              ),
            ],
          ),
        ),
      );

  Widget _activity() => Section<List<ActivityItem>>(
        name: 'recent activity',
        generation: _generation,
        load: () async => asList(
            await _data('/api/analytics/recent-activity/?limit=2'),
            ActivityItem.fromJson),
        builder: (context, items, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('RECENT ACTIVITY',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: PlayerColors.muted)),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No recent activity yet.',
                    style: TextStyle(color: PlayerColors.muted)),
              ),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    UserAvatar(
                        name: item.actorName,
                        image: item.actorAvatar,
                        radius: 16),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                  text: item.actorName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              TextSpan(text: ' ${item.action}'),
                            ]),
                            style: const TextStyle(fontSize: 13),
                          ),
                          if (item.createdAt != null)
                            Text(
                              formatRelativeTime(
                                  item.createdAt!, DateTime.now()),
                              style: const TextStyle(
                                  fontSize: 12, color: PlayerColors.muted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}
