import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../api/api_client.dart';
import '../../models/event.dart';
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
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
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
import '../verify_user_screen.dart';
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
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Rollin Community')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          // The bottom space keeps the last card above the navigation bar.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IntroVideoCard(api: _api, userId: user.id),
              if (!user.hasUsablePassword) _passwordNotice(),
              _hero(user),
              _rank(),
              _streak(),
              _points(),
              _mission(),
              _continuePlaying(),
              const SectionTitle('Community pulse'),
              _events(),
              _friends(),
              _activity(),
              _highlights(),
            ],
          ),
        ),
      ),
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

  Widget _hero(User user) => Panel(
        borderColor: AppTheme.primary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Welcome back, ${user.username}. Ready to roll?',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Compete, climb and win big this season.',
                style: TextStyle(color: AppTheme.textSecondary)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.icon(
                  onPressed: () => _openExternal(_playNowUrl),
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Play now'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _open(
                      ConnectionsScreen(api: _api, myId: widget.user.id)),
                  icon: const Icon(Icons.person_search),
                  label: const Text('Find players'),
                ),
                if (!user.isVerified)
                  OutlinedButton.icon(
                    onPressed: () => _open(const VerifyUserScreen()),
                    icon: const Icon(Icons.shield_outlined,
                        color: Colors.redAccent),
                    label: const Text('Verify now'),
                  ),
              ],
            ),
          ],
        ),
      );

  Widget _rank() => Section<XpStatus>(
        name: 'your rank',
        generation: _generation,
        load: XpService(_api).getStatus,
        builder: (context, xp, _) => Panel(
          onTap: () => _open(LevelsScreen(api: _api)),
          child: Row(
            children: [
              RankBadge(rank: xp.rank, badgeUrl: xp.rankBadgeUrl, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(xp.rankLabel,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    Text(xp.nextRankXp == null
                        ? '${formatPoints(xp.totalXp)} XP'
                        : '${formatPoints(xp.totalXp)} / ${formatPoints(xp.nextRankXp!)} XP'),
                    const SizedBox(height: 8),
                    ProgressBar(xp.rankProgressPercent / 100),
                    const SizedBox(height: 6),
                    Text(
                      xp.nextRank == null
                          ? 'Top rank reached'
                          : '${formatPoints(xp.xpToNextRank)} XP to the next rank',
                      style: const TextStyle(
                          color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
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

  Widget _points() => Section<PointsBalance>(
        name: 'your Reward Points',
        generation: _generation,
        load: PointsService(_api).getBalance,
        builder: (context, points, _) => Panel(
          onTap: () => _open(RewardsScreen(api: _api)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Reward Points',
                        style: TextStyle(color: AppTheme.textSecondary)),
                    Text('⭐ ${formatPoints(points.balance)} RP',
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              const Text('Redeem ›',
                  style: TextStyle(color: AppTheme.accent)),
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
          return Panel(
            onTap: () => _open(ChallengesScreen(api: _api)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's mission · $done of ${items.length} done",
                    style: const TextStyle(color: AppTheme.textSecondary)),
                const SizedBox(height: 8),
                if (next == null)
                  const Text('🏆 All missions complete!',
                      style: TextStyle(fontWeight: FontWeight.bold))
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(next.label,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold)),
                      ),
                      Text('+${next.xpValue} XP',
                          style: const TextStyle(color: AppTheme.accent)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ProgressBar(next.targetCount > 0
                      ? next.currentCount / next.targetCount
                      : 0),
                  const SizedBox(height: 4),
                  Text('${next.currentCount}/${next.targetCount}',
                      style: const TextStyle(fontSize: 12)),
                ],
                for (final item in others)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Text(item.icon.isEmpty ? '🎯' : item.icon),
                        const SizedBox(width: 8),
                        Expanded(child: Text(item.label)),
                        item.completed
                            ? const Icon(Icons.check_circle,
                                size: 18, color: Colors.greenAccent)
                            : Text(
                                '${item.currentCount}/${item.targetCount}'),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                const Text('View all challenges ›',
                    style: TextStyle(color: AppTheme.accent)),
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

  Widget _continuePlaying() => Section<List<RecentGame>>(
        name: 'recent games',
        generation: _generation,
        load: _loadRecentGames,
        builder: (context, games, _) => Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Continue playing',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: () => widget.onOpenTab(MainTab.games),
                    child: const Text('All games'),
                  ),
                ],
              ),
              if (games.isEmpty)
                const Text('Start playing to see your recent games here.'),
              for (final game in games.take(2))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading:
                      Text(game.emoji, style: const TextStyle(fontSize: 26)),
                  title: Text(game.label),
                  subtitle: Text(
                      'Last played ${formatRelativeTime(game.playedAt, DateTime.now())}'),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () {
                    final screen = gameScreen(game.slug, _api);
                    if (screen != null) _open(screen);
                  },
                ),
            ],
          ),
        ),
      );

  Widget _events() => Section<List<Event>>(
        name: 'events',
        generation: _generation,
        load: EventService(_api).getActiveEvents,
        builder: (context, events, _) => Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📅 Events',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('None scheduled yet'),
                ),
              for (final event in events.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(event.startDate == null
                      ? event.title
                      : '${event.title} · ${DateFormat('MMM d').format(event.startDate!.toLocal())}'),
                ),
            ],
          ),
        ),
      );

  Widget _friends() => Section<List<OnlineFriend>>(
        name: 'friends',
        generation: _generation,
        load: () async => onlineFriends(
            await _data('/api/social/connections/'), widget.user.id),
        builder: (context, friends, _) => Panel(
          child: Row(
            children: [
              const Expanded(
                child: Text('👥 Friends online',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              for (final friend in friends.take(3))
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: UserAvatar(
                      name: friend.username,
                      image: friend.avatar,
                      radius: 14),
                ),
              const SizedBox(width: 6),
              Text(friends.isEmpty
                  ? 'No one right now'
                  : '${friends.length} online'),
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
        builder: (context, items, _) => Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recent activity',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('No recent activity yet.'),
                ),
              for (final item in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: UserAvatar(
                      name: item.actorName,
                      image: item.actorAvatar,
                      radius: 16),
                  title: Text('${item.actorName} ${item.action}'),
                  subtitle: item.createdAt == null
                      ? null
                      : Text(formatRelativeTime(
                          item.createdAt!, DateTime.now())),
                ),
            ],
          ),
        ),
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
        builder: (context, posts, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: SectionTitle('Community highlights')),
                TextButton(
                  onPressed: () => widget.onOpenTab(MainTab.posts),
                  child: const Text('Full feed'),
                ),
              ],
            ),
            if (posts.isEmpty) const Panel(child: Text('No community posts yet.')),
            for (final post in posts) _postCard(post),
          ],
        ),
      );

  Widget _postCard(Post post) {
    final image = mediaUrl(post.image);
    final excerpt = post.content
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return Panel(
      padding: EdgeInsets.zero,
      onTap: () => _open(
          PostScreen(api: _api, myId: widget.user.id, postId: post.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image != null)
            Image.network(
              image,
              height: 150,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post.title.isEmpty ? 'Community post' : post.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                if (excerpt.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(excerpt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppTheme.textSecondary)),
                ],
                const SizedBox(height: 6),
                Text(
                  '${post.author?.username ?? 'Community'} · ${DateFormat('MMM d').format(post.createdAt.toLocal())}',
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
