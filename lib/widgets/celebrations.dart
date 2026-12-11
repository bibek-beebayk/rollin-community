import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';
import '../models/streak.dart';
import '../models/xp.dart';
import '../providers/auth_provider.dart';
import '../screens/rewards/rewards_screen.dart';
import '../screens/rewards/streak_card.dart';
import '../services/streak_service.dart';
import '../services/xp_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'rank_badge.dart';

/// Records today's visit for the login streak, then shows any popups that are
/// due: level up first, then the daily login reward, then streak progress.
class CelebrationHost extends StatefulWidget {
  final Widget child;
  final int userId;
  final ApiClient? api;

  const CelebrationHost(
      {super.key, required this.child, required this.userId, this.api});

  @override
  State<CelebrationHost> createState() => _CelebrationHostState();
}

class _CelebrationHostState extends State<CelebrationHost>
    with WidgetsBindingObserver {
  late final XpService _xp;
  late final StreakService _streaks;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    final api = widget.api ?? context.read<AuthProvider>().apiClient;
    _xp = XpService(api);
    _streaks = StreakService(api);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  /// Popups are a bonus, so a failed request just means no popup.
  Future<T?> _quietly<T>(Future<T> future) =>
      future.then<T?>((v) => v).catchError((Object e) {
        debugPrint('Celebration check failed: $e');
        return null;
      });

  // Only interrupt while the main screen is in front.
  bool get _canShow => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      final streak = await _quietly(_streaks.recordVisit());
      final status = await _quietly(_xp.getStatus());
      final progress = await _quietly(_xp.getDailyProgress());

      final levelUp = status?.pendingLevelUp;
      if (levelUp != null && _canShow) await _showLevelUp(levelUp);

      final login = progress
          ?.where((c) => c.slug == 'daily_login' && c.completed)
          .firstOrNull;
      if (login != null && await _dueToday('daily_login') && _canShow) {
        await _showDailyLogin(login.xpValue);
      }

      if (streak != null &&
          streak.currentStreak >= 1 &&
          streak.currentStreak < streak.targetDays &&
          await _dueToday('streak_progress') &&
          _canShow) {
        await _showStreak(streak);
      }
    } finally {
      _checking = false;
    }
  }

  String _key(String popup) => 'popup_shown_${popup}_${widget.userId}';

  String get _today => DateTime.now().toIso8601String().substring(0, 10);

  Future<bool> _dueToday(String popup) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(popup)) != _today;
  }

  Future<void> _markShown(String popup) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(popup), _today);
  }

  Future<void> _showLevelUp(PendingLevelUp levelUp) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _Popup(
        title: 'Level Up!',
        art: RankBadge(rank: levelUp.rank, size: 80),
        lines: [
          'You reached ${levelUp.rankLabel}',
          if (levelUp.bonusRp != null) '⭐ +${formatPoints(levelUp.bonusRp!)} RP',
          'Keep going, more rewards await at the next rank!',
        ],
        button: 'Awesome!',
        onButton: () => Navigator.pop(context),
      ),
    );
    // If this fails the popup simply shows again next time.
    await _quietly(_xp.acknowledgeLevelUp());
  }

  Future<void> _showDailyLogin(int xp) async {
    await _markShown('daily_login');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _Popup(
        title: 'Daily Login Reward',
        art: const Text('🎁', style: TextStyle(fontSize: 56)),
        lines: ['You got ⚡ $xp XP', 'Come back tomorrow for more!'],
        button: 'Nice!',
        onButton: () => Navigator.pop(context),
      ),
    );
  }

  Future<void> _showStreak(LoginStreak streak) async {
    await _markShown('streak_progress');
    if (!mounted) return;
    final left = streak.targetDays - streak.currentStreak;
    final viewRewards = await showDialog<bool>(
      context: context,
      builder: (context) => _Popup(
        title: '${streak.targetDays}-Day Streak',
        art: StreakDays(
            current: streak.currentStreak, target: streak.targetDays),
        lines: [
          "You're on fire! 🔥 $left more ${left == 1 ? 'day' : 'days'} to get ${formatMoney(streak.rewardAmount)} credit",
        ],
        button: 'View Streak Rewards',
        onButton: () => Navigator.pop(context, true),
      ),
    );
    if (viewRewards == true && mounted) {
      await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => RewardsScreen(api: widget.api)));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Popup extends StatelessWidget {
  final String title;
  final Widget art;
  final List<String> lines;
  final String button;
  final VoidCallback onButton;

  const _Popup({
    required this.title,
    required this.art,
    required this.lines,
    required this.button,
    required this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: AppTheme.accent,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 18),
                // Dialogs size to their content, so give wrapping art a width.
                SizedBox(width: 260, child: Center(child: art)),
                const SizedBox(height: 18),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(line, textAlign: TextAlign.center),
                  ),
                const SizedBox(height: 10),
                FilledButton(onPressed: onButton, child: Text(button)),
              ],
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
