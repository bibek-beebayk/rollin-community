import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/insights.dart';
import '../../services/insights_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/charts.dart';
import '../../widgets/panels.dart';

const _ranges = {7: '7 days', 30: '30 days', 90: '90 days', 365: '1 year'};
const _userTypes = {
  '': 'All users',
  'player': 'Players',
  'agent': 'Agents',
  'staff': 'Staff',
};
const _eventTypes = {
  '': 'All events',
  'page_view': 'Page views',
  'register': 'Registrations',
  'login': 'Logins',
  'redemption': 'Redemptions',
};

final _number = NumberFormat.decimalPattern();
final _money = NumberFormat.currency(symbol: '\$');

String _percent(double value) =>
    '${value > 0 ? '+' : ''}${value % 1 == 0 ? value.toInt() : value}%';

String _hours(double value) =>
    value >= 48 ? '${(value / 24).round()} days' : '${value.round()}h';

/// Traffic and business numbers.
class AnalyticsScreen extends StatefulWidget {
  final InsightsApi insights;

  const AnalyticsScreen({super.key, required this.insights});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _days = 30;
  String _userType = '';
  String _eventType = '';
  String _metric = 'Visits';

  Widget _rangeChips() => Wrap(
        spacing: 8,
        children: [
          for (final range in _ranges.entries)
            _Chip(range.value, _days == range.key,
                () => setState(() => _days = range.key)),
        ],
      );

  Widget _picker(String value, Map<String, String> options,
          ValueChanged<String> onChanged) =>
      PopupMenuButton<String>(
        color: AppTheme.surface,
        onSelected: (picked) => setState(() => onChanged(picked)),
        itemBuilder: (_) => [
          for (final option in options.entries)
            PopupMenuItem(value: option.key, child: Text(option.value)),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(options[value]!),
              const Icon(Icons.arrow_drop_down, color: Colors.white70),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          title: const Text('Analytics'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            indicatorColor: AppTheme.accent,
            tabs: [Tab(text: 'Traffic'), Tab(text: 'Business')],
          ),
        ),
        body: TabBarView(children: [_traffic(), _business()]),
      ),
    );
  }

  Widget _filtersAnd(List<Widget> filters, Widget content) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: filters,
            ),
          ),
          Expanded(child: content),
        ],
      );

  Widget _traffic() => _filtersAnd(
        [
          _rangeChips(),
          Row(
            children: [
              _picker(_userType, _userTypes, (v) => _userType = v),
              const SizedBox(width: 24),
              _picker(_eventType, _eventTypes, (v) => _eventType = v),
            ],
          ),
        ],
        AsyncView<Traffic>(
          // A new key loads again when a filter changes.
          key: ValueKey('traffic $_days $_userType $_eventType'),
          load: () => widget.insights.traffic(
              days: _days, userType: _userType, eventType: _eventType),
          builder: (context, data, _) => _trafficContent(data),
        ),
      );

  List<Widget> _trafficContent(Traffic data) {
    final series = {
      'Visits': data.visitsByDay,
      'Registrations': data.registrationsByDay,
      'Logins': data.loginsByDay,
    };
    return [
      _Stats([
        (
          'Visits',
          _number.format(data.visits),
          '${_percent(data.visitChange)} vs before'
        ),
        ('Unique visitors', _number.format(data.uniqueVisitors), ''),
        (
          'Registrations',
          _number.format(data.registrations),
          '${data.registrationRate}% of visitors'
        ),
        ('Logins', _number.format(data.logins), ''),
      ]),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final name in series.keys)
                  _Chip(name, _metric == name,
                      () => setState(() => _metric = name)),
              ],
            ),
            const SizedBox(height: 8),
            DailyBars(
              days: series[_metric]!,
              format: (v) =>
                  '${_number.format(v.round())} ${_metric.toLowerCase()}',
            ),
          ],
        ),
      ),
      for (final breakdown in data.breakdowns.entries)
        if (breakdown.value.isNotEmpty) ...[
          SectionTitle(breakdown.key),
          Panel(child: RankedBars(breakdown.value)),
        ],
      const SectionTitle('Recent events'),
      if (data.recentEvents.isEmpty)
        const Panel(child: Text('No events for this filter.')),
      for (final event in data.recentEvents)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title),
                    Text(
                      [
                        if (event.where.isNotEmpty) event.where,
                        if (event.username.isNotEmpty) 'by ${event.username}',
                      ].join(' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white60),
                    ),
                  ],
                ),
              ),
              if (event.createdAt case final at?)
                Text(shortAge(at),
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white60)),
            ],
          ),
        ),
    ];
  }

  Widget _business() => _filtersAnd(
        [_rangeChips()],
        AsyncView<Business>(
          key: ValueKey('business $_days'),
          load: () => widget.insights.business(days: _days),
          builder: (context, data, _) => _businessContent(data),
        ),
      );

  List<Widget> _businessContent(Business data) {
    final median = data.medianHoursToApprove;
    final oldest = data.oldestWaitingHours;
    return [
      _Stats([
        (
          'Paid out',
          _money.format(data.paidOut),
          '${_percent(data.paidOutChange)} vs before'
        ),
        (
          'Requests',
          _number.format(data.requests),
          '${data.paidCount} paid · ${data.rejectedCount} rejected'
        ),
        (
          'Typical approval time',
          median == null ? '—' : _hours(median),
          oldest == null ? 'Nothing waiting' : 'Oldest waiting ${_hours(oldest)}'
        ),
        ('Approval rate', '${data.approvalRate}%', 'Of reviewed requests'),
      ]),
      const SectionTitle('Paid out per day'),
      Panel(
          child:
              DailyBars(days: data.paidByDay, format: (v) => _money.format(v))),
      const SectionTitle('Signup to first redemption'),
      Panel(
        child: RankedBars(
          data.funnel,
          full: data.funnel.isEmpty ? 0 : data.funnel.first.count,
          showPercent: true,
        ),
      ),
      const SectionTitle('Requests by source'),
      Panel(
        child: data.requests == 0
            ? const Text('No requests in this range.')
            : RankedBars(data.sources),
      ),
      const SectionTitle('Top rejection reasons'),
      Panel(
        child: data.rejectionReasons.isEmpty
            ? const Text('No rejections in this range.')
            : RankedBars(data.rejectionReasons),
      ),
    ];
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip(this.label, this.selected, this.onTap);

  @override
  Widget build(BuildContext context) => ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: AppTheme.primary,
        labelStyle: const TextStyle(color: Colors.white),
        showCheckmark: false,
        onSelected: (_) => onTap(),
      );
}

/// Headline numbers, two to a row: (label, value, note).
class _Stats extends StatelessWidget {
  final List<(String, String, String)> stats;

  const _Stats(this.stats);

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < stats.length; i += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _stat(stats[i])),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < stats.length
                        ? _stat(stats[i + 1])
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
        ],
      );

  Widget _stat((String, String, String) stat) {
    final (label, value, note) = stat;
    const faint = TextStyle(fontSize: 12, color: Colors.white60);
    return Panel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: faint),
          const SizedBox(height: 4),
          Text(value,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          if (note.isNotEmpty) Text(note, style: faint),
        ],
      ),
    );
  }
}
