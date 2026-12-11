import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/home.dart';
import '../models/points.dart';
import '../models/streak.dart';
import '../models/user.dart';
import '../models/xp.dart';
import '../providers/auth_provider.dart';
import '../services/points_service.dart';
import '../services/streak_service.dart';
import '../services/xp_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/json_parse.dart';
import '../widgets/panels.dart';
import '../widgets/rank_badge.dart';
import '../widgets/section.dart';
import '../widgets/user_avatar.dart';
import 'rewards/challenges_screen.dart';
import 'rewards/leaderboards_screen.dart';
import 'rewards/levels_screen.dart';
import 'rewards/rewards_screen.dart';
import 'info/announcements_screen.dart';
import 'settings_screen.dart';
import 'username_setup_screen.dart' show validateUsername;

/// The player's own profile tab.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    if (user == null) return const SizedBox.shrink();
    return ProfileView(
      user: user,
      api: auth.apiClient,
      onSaveUsername: auth.updateUsername,
      onSavePhoto: auth.updateProfilePicture,
    );
  }
}

class ProfileView extends StatefulWidget {
  final User user;
  final ApiClient api;
  final Future<void> Function(String username) onSaveUsername;
  final Future<void> Function(String filePath) onSavePhoto;

  const ProfileView({
    super.key,
    required this.user,
    required this.api,
    required this.onSaveUsername,
    required this.onSavePhoto,
  });

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  static const _maxPhotoBytes = 5 * 1024 * 1024;

  int _generation = 0;
  bool _uploading = false;

  ApiClient get _api => widget.api;

  Future<void> _refresh() async => setState(() => _generation++);

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _refresh();
  }

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _changePhoto() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final file = picked?.files.firstOrNull;
    if (file?.path == null || !mounted) return;
    if (file!.size > _maxPhotoBytes) {
      _say('Image must be 5 MB or smaller.');
      return;
    }
    setState(() => _uploading = true);
    try {
      await widget.onSavePhoto(file.path!);
      if (mounted) _say('Profile picture updated.');
    } catch (e) {
      if (mounted) _say(errorText(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _editUsername() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UsernameDialog(
          current: widget.user.username, save: widget.onSaveUsername),
    );
    if (saved == true && mounted) _say('Username updated.');
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final xp = XpService(_api);
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => _open(const SettingsScreen()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          // The bottom space keeps the last card above the navigation bar.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _identity(user),
              Section<XpStatus>(
                name: 'XP progress',
                generation: _generation,
                load: xp.getStatus,
                builder: (context, status, _) => _rankProgress(status),
              ),
              _quickStats(),
              const SectionTitle('Achievements'),
              Section<List<Achievement>>(
                name: 'achievements',
                generation: _generation,
                load: xp.getAchievements,
                builder: (context, items, _) => _Achievements(items),
              ),
              const SectionTitle('Stats'),
              _Stats(api: _api, generation: _generation),
              const SectionTitle('More'),
              _link(Icons.campaign_outlined, 'Announcements',
                  'News from the Rollin team', AnnouncementsScreen(api: _api)),
              _link(Icons.card_giftcard, 'Rewards',
                  'Points, redemption and login streak', RewardsScreen(api: _api)),
              _link(Icons.flag_outlined, 'Challenges',
                  'Daily, weekly and special', ChallengesScreen(api: _api)),
              _link(Icons.military_tech_outlined, 'Rollin Levels',
                  'Ranks and perks', LevelsScreen(api: _api)),
              _link(Icons.leaderboard_outlined, 'Leaderboards',
                  'Top XP, wins and activity', LeaderboardsScreen(api: _api)),
              _link(Icons.settings_outlined, 'Settings',
                  'Account, help and legal', const SettingsScreen()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _link(IconData icon, String title, String subtitle, Widget page) =>
      Panel(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(page),
        ),
      );

  Widget _identity(User user) => Column(
        children: [
          Stack(
            children: [
              UserAvatar(
                  name: user.username,
                  image: user.profilePicture ?? user.avatar,
                  radius: 48),
              Positioned(
                right: 0,
                bottom: 0,
                child: IconButton.filled(
                  iconSize: 18,
                  tooltip: 'Change photo',
                  onPressed: _uploading ? null : _changePhoto,
                  icon: _uploading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.camera_alt),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(width: 48),
              Flexible(
                child: Text(user.username,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
              ),
              IconButton(
                icon: const Icon(Icons.edit, size: 18),
                tooltip: 'Edit username',
                onPressed: _editUsername,
              ),
            ],
          ),
          Text('Player · ${user.email}',
              style: const TextStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 16),
        ],
      );

  Widget _rankProgress(XpStatus xp) => Panel(
        borderColor: tierColor(xp.rank),
        onTap: () => _open(LevelsScreen(api: _api)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RankBadge(rank: xp.rank, badgeUrl: xp.rankBadgeUrl, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(xp.rankLabel.toUpperCase(),
                      style: TextStyle(
                          color: tierColor(xp.rank),
                          fontWeight: FontWeight.bold)),
                ),
                Text(xp.nextRankXp == null
                    ? '${formatPoints(xp.totalXp)} XP'
                    : '${formatPoints(xp.totalXp)} / ${formatPoints(xp.nextRankXp!)} XP'),
              ],
            ),
            const SizedBox(height: 10),
            ProgressBar(
                xp.nextRank == null ? 1 : xp.rankProgressPercent / 100,
                color: tierColor(xp.rank)),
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
      );

  /// Four tiles, including the next reward the streak will earn.
  Widget _quickStats() {
    Widget tile<T>(String title, Future<T> Function() load,
            String Function(T) value, Widget Function() page) =>
        Expanded(
          child: Section<T>(
            name: title.toLowerCase(),
            generation: _generation,
            load: load,
            builder: (context, data, _) => Panel(
              onTap: () => _open(page()),
              child: Column(
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: AppTheme.textSecondary, fontSize: 12)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value(data),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        );

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile<PointsBalance>(
                'Reward points',
                PointsService(_api).getBalance,
                (p) => formatPoints(p.balance),
                () => RewardsScreen(api: _api)),
            const SizedBox(width: 12),
            tile<XpStatus>(
                'Global rank',
                XpService(_api).getStatus,
                (x) => x.globalRank > 0 ? '#${formatPoints(x.globalRank)}' : '—',
                () => LeaderboardsScreen(api: _api)),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile<LoginStreak>(
                'Login streak',
                StreakService(_api).getStreak,
                (s) =>
                    '${s.currentStreak} ${s.currentStreak == 1 ? 'day' : 'days'}',
                () => RewardsScreen(api: _api)),
            const SizedBox(width: 12),
            tile<LoginStreak>(
                'Next streak reward',
                StreakService(_api).getStreak,
                (s) => s.rewardAvailable
                    ? 'Ready!'
                    : '${formatMoney(s.rewardAmount)} in ${s.daysRemaining}d',
                () => RewardsScreen(api: _api)),
          ],
        ),
      ],
    );
  }
}

class _Achievements extends StatelessWidget {
  final List<Achievement> items;

  const _Achievements(this.items);

  void _show(BuildContext context, Achievement a) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${a.icon.isEmpty ? '⭐' : a.icon} ${a.label}'),
        content: Text([
          if (a.description.isNotEmpty) a.description,
          !a.unlocked
              ? 'Locked'
              : a.earnedAt == null
                  ? 'Unlocked'
                  : 'Earned ${DateFormat('MMM d, y').format(a.earnedAt!.toLocal())}',
        ].join('\n\n')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Panel(child: Text('No achievements yet.'));
    final unlocked = items.where((a) => a.unlocked).length;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$unlocked of ${items.length} unlocked'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in items)
                ActionChip(
                  avatar: a.unlocked
                      ? Text(a.icon.isEmpty ? '⭐' : a.icon)
                      : const Icon(Icons.lock_outline, size: 16),
                  label: Text(a.label,
                      style: TextStyle(
                          color: a.unlocked ? null : Colors.white54)),
                  onPressed: () => _show(context, a),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stats extends StatefulWidget {
  final ApiClient api;
  final int generation;

  const _Stats({required this.api, required this.generation});

  @override
  State<_Stats> createState() => _StatsState();
}

class _StatsState extends State<_Stats> {
  static const _ranges = [
    ('all', 'All time'),
    ('week', 'Week'),
    ('month', 'Month'),
  ];
  static const _games = [
    ('plinko', 'Plinko', '🎯'),
    ('slots', 'Rollin 3x3', '🎰'),
    ('rocket', 'Rocket', '🚀'),
    ('hilo', 'Hi-Lo', '🃏'),
  ];

  String _range = 'all';

  String _multiplier(double? value) =>
      value == null ? '—' : '${value.toStringAsFixed(2)}x';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (key, label) in _ranges)
              ChoiceChip(
                label: Text(label),
                selected: _range == key,
                onSelected: (_) => setState(() => _range = key),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Section<PlayerStats>(
          key: ValueKey(_range),
          name: 'stats',
          generation: widget.generation,
          load: () async => PlayerStats.fromJson(asMap(unwrapData(
              await widget.api.get('/api/games/stats/?range=$_range')))),
          builder: (context, stats, _) {
            final total = stats.total;
            if (total.roundsPlayed == 0) {
              return Panel(
                child: Text(switch (_range) {
                  'week' => 'No rounds this week',
                  'month' => 'No rounds this month',
                  _ => 'No rounds yet',
                }),
              );
            }
            return Panel(
              child: Column(
                children: [
                  _row('Rounds played', formatPoints(total.roundsPlayed)),
                  _row('Total wins', formatPoints(total.totalWins)),
                  _row('Win rate', '${total.winRate}%'),
                  _row('Highest multiplier',
                      _multiplier(total.highestMultiplier)),
                  const Divider(),
                  for (final (slug, name, emoji) in _games)
                    _gameRow(name, emoji, stats.games[slug]),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _gameRow(String name, String emoji, GameStats? game) {
    final played = game != null && game.roundsPlayed > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name),
                Text(
                  played
                      ? '${game.totalWins} / ${game.roundsPlayed} wins · ${game.winRate}%'
                      : 'No rounds yet',
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(played ? 'Best ${_multiplier(game.highestMultiplier)}' : '—'),
        ],
      ),
    );
  }
}

class _UsernameDialog extends StatefulWidget {
  final String current;
  final Future<void> Function(String) save;

  const _UsernameDialog({required this.current, required this.save});

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  late final _controller = TextEditingController(text: widget.current);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = _controller.text.trim();
    if (value == widget.current) {
      Navigator.pop(context);
      return;
    }
    final invalid = validateUsername(value);
    setState(() => _error = invalid);
    if (invalid != null) return;

    setState(() => _saving = true);
    try {
      await widget.save(value);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Edit username'),
        content: TextField(
          controller: _controller,
          enabled: !_saving,
          autocorrect: false,
          maxLength: 150,
          decoration: InputDecoration(errorText: _error, errorMaxLines: 3),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      );
}
