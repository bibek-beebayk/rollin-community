import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../models/xp.dart';
import '../../providers/auth_provider.dart';
import '../../services/xp_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';

typedef _ChallengesData = ({List<ChallengeProgress> items, XpStatus? status});

double _ratio(ChallengeProgress c) =>
    c.targetCount > 0 ? c.currentCount / c.targetCount : 0;

/// Unfinished challenges, closest to done first.
List<ChallengeProgress> nextChallenges(Iterable<ChallengeProgress> items) =>
    items.where((c) => !c.completed).toList()
      ..sort((a, b) {
        final byRatio = _ratio(b).compareTo(_ratio(a));
        return byRatio != 0 ? byRatio : b.xpValue.compareTo(a.xpValue);
      });

class ChallengesScreen extends StatefulWidget {
  final ApiClient? api;

  const ChallengesScreen({super.key, this.api});

  @override
  State<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends State<ChallengesScreen> {
  static const _tabs = [
    ('daily', 'Daily'),
    ('weekly', 'Weekly'),
    ('event', 'Special'),
  ];
  static const _empty = {
    'daily': 'No daily challenges configured right now.',
    'weekly': 'No weekly challenges running right now - check back soon.',
    'event': 'No limited-time events running right now - check back soon.',
  };

  late final XpService _service;
  late final Timer _clock;
  String? _tab;

  @override
  void initState() {
    super.initState();
    _service =
        XpService(widget.api ?? context.read<AuthProvider>().apiClient);
    // Keeps the countdowns current.
    _clock = Timer.periodic(
        const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<_ChallengesData> _load() async {
    final status = _service
        .getStatus()
        .then<XpStatus?>((s) => s)
        .catchError((Object _) => null);
    final items = await _service.getDailyProgress();
    return (items: items, status: await status);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Challenges')),
      body: AsyncView<_ChallengesData>(
        load: _load,
        builder: (context, data, _) => _content(data),
      ),
    );
  }

  List<Widget> _content(_ChallengesData data) {
    final now = DateTime.now();
    List<ChallengeProgress> inPeriod(String p) =>
        data.items.where((c) => c.period == p).toList();
    // Open on the first period that has anything in it.
    final tab = _tab ??
        _tabs
            .map((t) => t.$1)
            .firstWhere((p) => inPeriod(p).isNotEmpty, orElse: () => 'daily');
    final daily = inPeriod('daily');
    final dailyDone = daily.where((c) => c.completed).length;
    final xpLeft = daily
        .where((c) => !c.completed)
        .fold(0, (sum, c) => sum + c.xpValue);
    final next = nextChallenges(data.items);
    final active = inPeriod(tab);
    final completed = active.where((c) => c.completed).toList();
    final status = data.status;

    return [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Today: $dailyDone of ${daily.length} done',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ProgressBar(daily.isEmpty ? 0 : dailyDone / daily.length,
                color: Colors.greenAccent),
            const SizedBox(height: 8),
            Text(
              daily.isEmpty
                  ? 'No daily challenges today'
                  : dailyDone == daily.length
                      ? 'All done for today'
                      : '+${formatPoints(xpLeft)} XP still available',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
      ),
      if (status != null)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rank progress: ${status.rankLabel}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              ProgressBar(status.rankProgressPercent / 100),
              const SizedBox(height: 8),
              Text(
                status.nextRank == null
                    ? 'Top rank reached'
                    : '${formatPoints(status.xpToNextRank)} XP to next rank',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      if (next.isNotEmpty) ...[
        const SectionTitle('Next up'),
        _ChallengeCard(next.first, now: now),
      ],
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        children: [
          for (final (period, label) in _tabs)
            ChoiceChip(
              label: Text('$label (${inPeriod(period).length})'),
              selected: tab == period,
              onSelected: (_) => setState(() => _tab = period),
            ),
        ],
      ),
      const SizedBox(height: 12),
      if (active.isEmpty) Panel(child: Text(_empty[tab]!)),
      for (final item in nextChallenges(active))
        _ChallengeCard(item, now: now),
      if (completed.isNotEmpty) ...[
        SectionTitle(switch (tab) {
          'daily' => 'Completed today',
          'weekly' => 'Completed this week',
          _ => 'Completed',
        }),
        for (final item in completed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.check_circle, color: Colors.greenAccent),
            title: Text(item.label),
            trailing: Text('+${item.xpValue} XP earned'),
          ),
      ],
    ];
  }
}

class _ChallengeCard extends StatelessWidget {
  final ChallengeProgress item;
  final DateTime now;

  const _ChallengeCard(this.item, {required this.now});

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(item.icon.isEmpty ? '🎯' : item.icon,
                  style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(item.label,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              Text('+${item.xpValue} XP',
                  style: const TextStyle(color: AppTheme.accent)),
            ],
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(item.description,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13)),
          ],
          const SizedBox(height: 10),
          ProgressBar(_ratio(item)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${item.currentCount} / ${item.targetCount}',
                  style: const TextStyle(fontSize: 12)),
              Text(describeTiming(item.period, item.resetsAt, now),
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}
