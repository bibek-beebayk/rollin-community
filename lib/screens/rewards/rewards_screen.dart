import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../models/points.dart';
import '../../models/streak.dart';
import '../../providers/auth_provider.dart';
import '../../services/points_service.dart';
import '../../services/streak_service.dart';
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../utils/points_activity.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import 'redeem_points_sheet.dart';
import 'streak_card.dart';

typedef _RewardsData = ({
  PointsBalance balance,
  PointsInfo info,
  LoginStreak? streak,
});

/// Reward Points balance, redemption, login streak and history.
class RewardsScreen extends StatelessWidget {
  /// Defaults to the signed-in player's client.
  final ApiClient? api;

  const RewardsScreen({super.key, this.api});

  @override
  Widget build(BuildContext context) {
    final client = api ?? context.read<AuthProvider>().apiClient;
    final points = PointsService(client);
    final streaks = StreakService(client);

    Future<_RewardsData> load() async {
      // A streak failure shouldn't hide the points balance.
      final streak = streaks
          .getStreak()
          .then<LoginStreak?>((s) => s)
          .catchError((Object _) => null);
      final balance = points.getBalance();
      final info = points.getInfo();
      final results = await Future.wait<Object?>([balance, info, streak]);
      return (
        balance: results[0] as PointsBalance,
        info: results[1] as PointsInfo,
        streak: results[2] as LoginStreak?,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Rewards')),
      body: AsyncView<_RewardsData>(
        load: load,
        builder: (context, data, reload) => [
          _BalanceCard(
              balance: data.balance,
              info: data.info,
              service: points,
              onRedeemed: reload),
          if (data.streak != null)
            StreakCard(
                streak: data.streak!, service: streaks, onChanged: reload),
          if (data.info.earnActions.isNotEmpty) ...[
            const SectionTitle('Ways to earn'),
            Panel(
              child: Column(
                children: [
                  for (final (i, action)
                      in data.info.earnActions.take(8).indexed) ...[
                    if (i > 0)
                      const Divider(height: 22, color: PlayerColors.border),
                    Row(
                      children: [
                        const IconTile(Icons.bolt, color: PlayerColors.gold),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(action.label,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700)),
                              if (action.description.isNotEmpty)
                                Text(action.description,
                                    style: const TextStyle(
                                        color: PlayerColors.muted,
                                        fontSize: 12)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        TagPill('+${formatPoints(action.pointsValue)} RP',
                            color: PlayerColors.gold.withValues(alpha: 0.16),
                            textColor: PlayerColors.gold),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SectionTitle('Recent activity'),
          // A new key on each refresh reloads the history too.
          _Activity(key: ObjectKey(data.balance), service: points),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  final PointsBalance balance;
  final PointsInfo info;
  final PointsService service;
  final Future<void> Function() onRedeemed;

  const _BalanceCard({
    required this.balance,
    required this.info,
    required this.service,
    required this.onRedeemed,
  });

  Future<void> _redeem(BuildContext context) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => RedeemPointsSheet(
        service: service,
        balance: balance.balance,
        minimum: info.minRedemptionPoints,
        rate: info.rpToCreditRate,
      ),
    );
    if (sent == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Points redemption request submitted.')));
      await onRedeemed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final minimum = info.minRedemptionPoints;
    final ready = balance.balance >= minimum;
    final active = balance.activeRedemption;

    return Panel(
      borderColor: PlayerColors.gold.withValues(alpha: 0.45),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Current Reward Points',
              style: TextStyle(color: PlayerColors.muted)),
          const SizedBox(height: 4),
          Text('⭐ ${formatPoints(balance.balance)}',
              style: displayStyle(context, 38, color: PlayerColors.gold)),
          if (info.rpToCreditRate > 0)
            Text(
                '≈ ${formatMoney(balance.balance * info.rpToCreditRate)} credit'),
          Text('Lifetime earned ${formatPoints(balance.lifetimeEarned)}',
              style:
                  const TextStyle(color: PlayerColors.muted, fontSize: 12)),
          const SizedBox(height: 12),
          ProgressBar(minimum > 0 ? balance.balance / minimum : 1),
          const SizedBox(height: 6),
          Text(
            ready
                ? '✓ Ready to redeem'
                : '${formatPoints(minimum - balance.balance)} RP to go (minimum ${formatPoints(minimum)})',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (active != null)
            Text(
              'Redemption request for ${formatPoints(active.pointsAmount)} points · ${active.statusLabel}',
              style: const TextStyle(color: PlayerColors.gold),
            )
          else
            SizedBox(
              width: double.infinity,
              child: GoldButton('Redeem',
                  large: true,
                  onPressed: ready ? () => _redeem(context) : null),
            ),
        ],
      ),
    );
  }
}

class _Activity extends StatefulWidget {
  final PointsService service;

  const _Activity({super.key, required this.service});

  @override
  State<_Activity> createState() => _ActivityState();
}

class _ActivityState extends State<_Activity> {
  final List<PointsLedgerEntry> _entries = [];
  ActivityFilter _filter = ActivityFilter.all;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.service.getLedger(offset: _entries.length);
      if (!mounted) return;
      setState(() {
        _entries.addAll(page.entries);
        _hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = groupRounds(_entries.where(_filter.matches).toList());
    final now = DateTime.now();
    final children = <Widget>[];
    String? heading;
    for (final row in rows) {
      final created = row.first.createdAt;
      final day = created == null ? '' : formatDayHeading(created, now);
      if (day != heading) {
        heading = day;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Text(day,
              style:
                  const TextStyle(color: PlayerColors.muted, fontSize: 12)),
        ));
      }
      children.add(row.isRun ? _runTile(row) : _entryTile(row.first));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final filter in ActivityFilter.values)
              ChoiceChip(
                label: Text(filter.label),
                selected: _filter == filter,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
        ...children,
        if (!_loading && _error == null && rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(_entries.isEmpty
                ? 'No points activity yet.'
                : 'No matching activity in loaded entries.'),
          ),
        if (_error != null) Text(_error!),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_hasMore || _error != null)
          Center(
            child: TextButton(
              onPressed: _loadMore,
              child: Text(_error != null ? 'Retry' : 'Load more'),
            ),
          ),
      ],
    );
  }

  String _time(PointsLedgerEntry entry) => entry.createdAt == null
      ? ''
      : DateFormat('h:mm a').format(entry.createdAt!.toLocal());

  Widget _delta(double value) => Text(
        formatSignedPoints(value),
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: value >= 0 ? Colors.greenAccent : Colors.redAccent,
        ),
      );

  Widget _entryTile(PointsLedgerEntry entry) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Text(entryEmoji(entry), style: const TextStyle(fontSize: 22)),
        title: Text(entryLabel(entry)),
        subtitle: Text(
            '${_time(entry)} · Balance ${formatPoints(entry.balanceAfter)}'),
        trailing: _delta(entry.delta),
      );

  Widget _runTile(ActivityRow row) => ExpansionTile(
        key: ValueKey(row.first.id),
        tilePadding: EdgeInsets.zero,
        shape: const Border(),
        leading:
            Text(entryEmoji(row.first), style: const TextStyle(fontSize: 22)),
        title: Text('${entryLabel(row.first)} · ${row.entries.length} rounds'),
        subtitle: Text('${_time(row.first)} · net'),
        trailing: _delta(row.delta),
        children: [for (final entry in row.entries) _entryTile(entry)],
      );
}
