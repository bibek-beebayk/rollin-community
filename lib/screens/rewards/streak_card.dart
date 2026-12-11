import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/streak.dart';
import '../../providers/auth_provider.dart';
import '../../services/streak_service.dart';
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';

/// The days of the current streak, with the reward on the last one.
class StreakDays extends StatelessWidget {
  final int current;
  final int target;

  const StreakDays({super.key, required this.current, required this.target});

  @override
  Widget build(BuildContext context) {
    Widget tile(int day) {
      final done = day <= current;
      final goal = day == target && !done;
      return Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: done ? PlayerColors.gradient : null,
          color: done
              ? null
              : goal
                  ? PlayerColors.gold.withValues(alpha: 0.08)
                  : PlayerColors.track,
          border: goal
              ? Border.all(color: PlayerColors.gold, width: 1.5)
              : null,
        ),
        child: done
            ? const Icon(Icons.check, size: 18, color: Colors.white)
            : Text('$day',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: goal ? PlayerColors.gold : PlayerColors.muted)),
      );
    }

    // Long streaks continue on more rows of seven. (No LayoutBuilder: this is
    // also shown in a dialog, which needs to measure its content.)
    final perRow = target.clamp(1, 7);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var first = 1; first <= target; first += perRow)
          Padding(
            padding: EdgeInsets.only(top: first == 1 ? 0 : 6),
            child: Row(
              children: [
                for (var day = first; day < first + perRow; day++) ...[
                  if (day > first) const SizedBox(width: 6),
                  Expanded(
                      child: day <= target ? tile(day) : const SizedBox()),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class StreakCard extends StatelessWidget {
  final LoginStreak streak;
  final StreakService service;
  final VoidCallback onChanged;

  const StreakCard({
    super.key,
    required this.streak,
    required this.service,
    required this.onChanged,
  });

  Future<void> _requestReward(BuildContext context) async {
    final knownUsername =
        context.read<AuthProvider>().user?.externalUserId?.trim() ?? '';
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _HiRollinDialog(
        reward: '${formatMoney(streak.rewardAmount)} credit',
        initialUsername: knownUsername,
        submit: (username) =>
            service.requestRedemption(hiRollinUsername: username),
      ),
    );
    if (sent == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Redeem request submitted.')));
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reward = '${formatMoney(streak.rewardAmount)} credit';
    final done = streak.currentStreak.clamp(0, streak.targetDays);
    final nextDay = (streak.currentStreak + 1).clamp(0, streak.targetDays);
    final active = streak.activeRedemption;
    final last = streak.lastRedemption;

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(Icons.local_fire_department_outlined,
                  color: Color(0xFFFB923C)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Login streak',
                        style: TextStyle(
                            fontSize: 13, color: PlayerColors.muted)),
                    Text(
                      '${streak.currentStreak} ${streak.currentStreak == 1 ? 'day' : 'days'}',
                      style: displayStyle(context, 22),
                    ),
                  ],
                ),
              ),
              Text('Day ${streak.targetDays}: $reward',
                  style: const TextStyle(
                      color: PlayerColors.muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 14),
          Center(child: StreakDays(current: done, target: streak.targetDays)),
          const SizedBox(height: 14),
          if (active != null)
            Text('Redeem request: ${active.statusLabel}')
          else if (streak.rewardAvailable)
            SizedBox(
              width: double.infinity,
              child: GoldButton('Request redeem ($reward)',
                  onPressed: () => _requestReward(context)),
            )
          else
            Text(
              'Come back tomorrow for day $nextDay. ${streak.daysRemaining} '
              '${streak.daysRemaining == 1 ? 'day' : 'days'} to your $reward.',
              style: const TextStyle(color: PlayerColors.muted, fontSize: 13),
            ),
          if (active == null && last != null) ...[
            const SizedBox(height: 10),
            Text(
              'Last request: ${formatMoney(last.amount)} · ${last.statusLabel}'
              '${last.staffNote.isEmpty ? '' : '\n${last.staffNote}'}',
              style:
                  const TextStyle(color: PlayerColors.muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _HiRollinDialog extends StatefulWidget {
  final String reward;
  final String initialUsername;
  final Future<void> Function(String username) submit;

  const _HiRollinDialog({
    required this.reward,
    required this.initialUsername,
    required this.submit,
  });

  @override
  State<_HiRollinDialog> createState() => _HiRollinDialogState();
}

class _HiRollinDialogState extends State<_HiRollinDialog> {
  late final _controller =
      TextEditingController(text: widget.initialUsername);
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _controller.text.trim();
    if (username.isEmpty) {
      setState(() => _error = 'Hi-Rollin account username is required.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.submit(username);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Hi-Rollin account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                'Enter the Hi-Rollin account username where the ${widget.reward} should be applied.'),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              enabled: !_sending,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Hi-Rollin username',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: Text(_sending ? 'Submitting...' : 'Submit Request'),
        ),
      ],
    );
  }
}
