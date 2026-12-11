import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/dashboard.dart';
import '../../models/staff_request.dart';
import '../../models/support.dart';
import '../../services/dashboard_api.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/panels.dart';
import 'request_detail_screen.dart';
import 'requests_screen.dart';

const _activityKinds = {
  '': 'All',
  'reward': 'Rewards',
  'post': 'Posts',
  'support': 'Support',
  'account': 'Accounts',
};

/// What needs staff today, then how the community is doing.
class HomeScreen extends StatefulWidget {
  final DashboardApi dashboard;
  final RequestsApi requests;
  final SupportApi support;
  final VoidCallback onOpenChats;

  const HomeScreen({
    super.key,
    required this.dashboard,
    required this.requests,
    required this.support,
    required this.onOpenChats,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Each part loads on its own, so one failure doesn't blank the rest.
  HomeStats? _stats;
  SupportSummary? _summary;
  RequestPage? _queue;
  List<ActivityItem>? _activity;
  String _kind = '';
  bool _expanded = false;
  bool _loading = true;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    String? error;
    Future<void> part<T>(Future<T> request, void Function(T) store) async {
      try {
        store(await request);
      } catch (e) {
        error = errorText(e);
      }
    }

    await Future.wait([
      part(widget.dashboard.stats(), (v) => _stats = v),
      part(widget.support.summary(), (v) => _summary = v),
      part(widget.requests.list(), (v) => _queue = v),
      _loadActivity().catchError((Object e) {
        error = errorText(e);
      }),
    ]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
  }

  Future<void> _loadActivity() async {
    final kind = _kind;
    final items = await widget.dashboard
        .activity(kind: kind, limit: _expanded ? 20 : 8);
    // Ignore a reply for a filter that is no longer selected.
    if (mounted && kind == _kind) setState(() => _activity = items);
  }

  Future<void> _changeActivity({String? kind, bool? expanded}) async {
    setState(() {
      if (kind != null) {
        _kind = kind;
        _activity = null;
      }
      _expanded = expanded ?? false;
    });
    try {
      await _loadActivity();
    } catch (e) {
      if (mounted) {
        setState(() {
          _activity ??= [];
          _error = errorText(e);
        });
      }
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) await _refresh();
  }

  void _openQueue({String status = 'needs_action', String source = ''}) =>
      _push(RequestsScreen(
        requests: widget.requests,
        support: widget.support,
        initialStatus: status,
        initialSource: source,
      ));

  Future<void> _quickReview(StaffRequest request, String action) async {
    final note = await confirmReview(context, request, action);
    if (note == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.requests.review(request, action, note);
      messenger.showSnackBar(SnackBar(content: Text('Request $action')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Home'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _refresh,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              color: AppTheme.accent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_error != null)
                    Panel(
                      borderColor: Colors.redAccent,
                      child: Text('Could not refresh everything: $_error'),
                    ),
                  ..._actionNeeded(),
                  ..._health(),
                  ..._oldestRequests(),
                  ..._recentActivity(),
                ],
              ),
            ),
    );
  }

  List<Widget> _actionNeeded() {
    final queue = _queue;
    final stats = _stats;
    // Show nothing rather than zeroes if the numbers never arrived.
    if (queue == null && stats == null && _summary == null) return [];
    final pending = queue?.counts.pending;
    final approved = queue?.counts.approved;
    final points = stats?.pendingPoints;
    final unanswered = _summary?.waitingTotal ?? stats?.unansweredChats;
    final allClear = pending == 0 && approved == 0 && unanswered == 0;

    String age(DateTime? since, String fallback) =>
        since == null ? fallback : 'Oldest ${shortAge(since)}';

    return [
      const SectionTitle('Action needed'),
      if (allClear)
        const Panel(
          child: Text('All caught up. Nothing is waiting for staff.'),
        )
      else ...[
        _pair(
          _Stat(
            label: 'Pending redemptions',
            value: pending,
            detail: pending == 0
                ? 'No pending requests'
                : age(stats?.oldestPendingRedemption, 'Awaiting review'),
            onTap: () => _openQueue(status: 'pending'),
          ),
          _Stat(
            label: 'Ready to complete',
            value: approved,
            detail: approved == 0 ? 'Nothing to pay out' : 'Approved',
            onTap: () => _openQueue(status: 'approved'),
          ),
        ),
        _pair(
          _Stat(
            label: 'Points redemptions',
            value: points,
            detail: points == 0 ? 'Points queue clear' : 'Pending',
            onTap: () => _openQueue(source: 'points'),
          ),
          _Stat(
            label: 'Unanswered chats',
            value: unanswered,
            detail: unanswered == 0
                ? 'All chats answered'
                : age(_summary?.oldestWaiting ?? stats?.oldestUnanswered,
                    'Need a reply'),
            onTap: widget.onOpenChats,
          ),
        ),
      ],
    ];
  }

  List<Widget> _health() {
    final stats = _stats;
    if (stats == null) return [];
    return [
      const SectionTitle('Community health'),
      _pair(
        _Stat(
          label: 'Members',
          value: stats.members,
          detail: '+${stats.newMembersThisWeek} this week',
        ),
        _Stat(
          label: 'Online now',
          value: stats.onlineNow,
          detail: 'Last 15 minutes',
        ),
      ),
      _pair(
        _Stat(
          label: 'Active events',
          value: stats.activeEvents,
          detail: 'Running now',
        ),
        _Stat(
          label: 'Redeemable bonuses',
          value: stats.redeemableBonuses,
          detail: 'Players who can claim',
        ),
      ),
    ];
  }

  List<Widget> _oldestRequests() {
    final queue = _queue;
    if (queue == null) return [];
    return [
      const SectionTitle('Oldest requests'),
      if (queue.results.isEmpty)
        const Panel(child: Text('Queue is clear.')),
      for (final request in queue.results.take(5))
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            RequestTile(
              request: request,
              onTap: () => _push(RequestDetailScreen(
                request: request,
                requests: widget.requests,
                support: widget.support,
              )),
            ),
            if (request.isPending || request.isApproved)
              TextButton(
                onPressed: () => _quickReview(
                    request, request.isPending ? 'approved' : 'completed'),
                child: Text(request.isPending ? 'Approve' : 'Complete'),
              ),
          ],
        ),
      if (queue.results.isNotEmpty)
        Center(
          child: TextButton(
            onPressed: _openQueue,
            child: const Text('See all requests'),
          ),
        ),
    ];
  }

  List<Widget> _recentActivity() {
    final activity = _activity;
    final rows = activity == null ? null : activityRows(activity);
    final shown = rows == null
        ? null
        : (_expanded ? rows : rows.take(5).toList());
    return [
      const SectionTitle('Recent activity'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final entry in _activityKinds.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: _kind == entry.key,
                  selectedColor: AppTheme.primary,
                  labelStyle: const TextStyle(color: Colors.white),
                  showCheckmark: false,
                  onSelected: (_) => _changeActivity(kind: entry.key),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      if (shown == null)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (shown.isEmpty)
        const Panel(child: Text('No recent activity in this category.'))
      else ...[
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (final row in shown)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(row.text,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                      if (row.createdAt case final at?) ...[
                        const SizedBox(width: 10),
                        Text(shortAge(at),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white60)),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (!_expanded && activity!.length >= 5)
          Center(
            child: TextButton(
              onPressed: () => _changeActivity(expanded: true),
              child: const Text('See more'),
            ),
          ),
      ],
    ];
  }

  /// Two cards side by side, the same height.
  Widget _pair(Widget left, Widget right) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        ),
      );
}

class _Stat extends StatelessWidget {
  final String label;

  /// Null when it couldn't be loaded.
  final int? value;
  final String detail;
  final VoidCallback? onTap;

  const _Stat({
    required this.label,
    required this.value,
    required this.detail,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final waiting = onTap != null && (value ?? 0) > 0;
    // Not Panel: both cards in a row must stretch to the same height.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: waiting
                  ? AppTheme.accent.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.06)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white70)),
                const SizedBox(height: 4),
                Text(
                  value == null ? '—' : '$value',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: waiting ? AppTheme.accent : Colors.white,
                  ),
                ),
                Text(value == null ? 'Could not load' : detail,
                    style:
                        const TextStyle(fontSize: 11, color: Colors.white60)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
