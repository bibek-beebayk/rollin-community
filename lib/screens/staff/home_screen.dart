import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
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
  final String username;

  /// Whether you hold a support station.
  final bool onDuty;

  /// Told how many chats are waiting each time that is loaded.
  final void Function(int waiting)? onWaiting;

  // Shortcuts. Each button shows only if its callback is given.
  final VoidCallback? onAnnounce;
  final VoidCallback? onFindMember;
  final VoidCallback? onAnalytics;

  const HomeScreen({
    super.key,
    required this.dashboard,
    required this.requests,
    required this.support,
    required this.onOpenChats,
    this.username = '',
    this.onDuty = false,
    this.onWaiting,
    this.onAnnounce,
    this.onFindMember,
    this.onAnalytics,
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
    final waiting = _waiting;
    if (waiting != null) widget.onWaiting?.call(waiting);
  }

  int? get _waiting => _summary?.waitingTotal ?? _stats?.unansweredChats;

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
      _expanded = expanded ?? _expanded;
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

  void _openQueue([String status = 'pending']) => _push(RequestsScreen(
        requests: widget.requests,
        support: widget.support,
        initialStatus: status,
      ));

  Future<void> _quickReview(StaffRequest request, String action) async {
    if (await reviewFromList(context, widget.requests, request, action) &&
        mounted) {
      await _refresh();
    }
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    final part = hour < 12 ? 'morning' : (hour < 18 ? 'afternoon' : 'evening');
    return widget.username.isEmpty
        ? 'Good $part'
        : 'Good $part, ${widget.username}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refresh,
                color: AppTheme.accent,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    _header(),
                    if (_error != null)
                      Panel(
                        borderColor: Colors.redAccent,
                        child: Text('Could not refresh everything: $_error'),
                      ),
                    ..._chats(),
                    ..._redemptions(),
                    ..._community(),
                    ..._shortcuts(),
                    ..._latest(),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_greeting,
                      style: GoogleFonts.outfit(
                          fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.circle,
                          size: 8,
                          color: widget.onDuty
                              ? Colors.greenAccent
                              : Colors.white38),
                      const SizedBox(width: 6),
                      Text(widget.onDuty ? 'On duty' : 'Off duty',
                          style: const TextStyle(
                              fontSize: 13, color: Colors.white70)),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.username.isNotEmpty)
              CircleAvatar(
                radius: 22,
                backgroundColor: AppTheme.primary,
                child: Text(widget.username[0].toUpperCase(),
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      );

  /// The one thing most likely to need you.
  List<Widget> _chats() {
    final waiting = _waiting;
    if (waiting == null) return [];
    if (waiting == 0) {
      return [
        _DoneRow(
          title: 'All chats answered',
          detail: 'Nobody is waiting for a reply',
          action: 'Open',
          onTap: widget.onOpenChats,
        ),
      ];
    }
    final oldest = _summary?.oldestWaiting ?? _stats?.oldestUnanswered;
    final unrouted = _summary?.unroutedCount ?? 0;
    final details = [
      if (oldest != null) 'Oldest ${shortAge(oldest)}',
      if (unrouted > 0) '$unrouted with no station',
    ].join(' · ');
    return [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2340),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF5B4688)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('$waiting',
                    style: GoogleFonts.outfit(
                        fontSize: 48,
                        height: 1,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.accent)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          waiting == 1
                              ? 'chat waiting for a reply'
                              : 'chats waiting for a reply',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      if (details.isNotEmpty)
                        Text(details,
                            style: const TextStyle(
                                fontSize: 13, color: Color(0xFFC9C3DA))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: widget.onOpenChats,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: const Color(0xFF16121F),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Answer chats',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _redemptions() {
    final queue = _queue;
    // Show nothing rather than zeroes if the numbers never arrived.
    if (queue == null) return [];
    final pending = queue.counts.pending;
    final approved = queue.counts.approved;
    if (pending == 0 && approved == 0) {
      return [
        const SmallTitle('Redemptions'),
        _DoneRow(
          title: 'All caught up',
          detail: 'Nothing to review or pay out',
          action: 'View',
          onTap: _openQueue,
        ),
      ];
    }
    final oldest = _stats?.oldestPendingRedemption;
    return [
      const SmallTitle('Redemptions'),
      Row(
        children: [
          Expanded(
            child: _Count(
              value: pending,
              label: 'To review',
              detail: pending > 0 && oldest != null
                  ? 'Oldest ${shortAge(oldest)}'
                  : null,
              onTap: () => _openQueue('pending'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Count(
              value: approved,
              label: 'To pay',
              onTap: () => _openQueue('approved'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      for (final request in queue.results.take(3))
        RequestCard(
          request: request,
          onTap: () => _push(RequestDetailScreen(
            request: request,
            requests: widget.requests,
            support: widget.support,
          )),
          onReview: (action) => _quickReview(request, action),
        ),
    ];
  }

  List<Widget> _community() {
    final stats = _stats;
    if (stats == null) return [];
    final extra = [
      if (stats.activeEvents > 0)
        '${stats.activeEvents} active '
            '${stats.activeEvents == 1 ? 'event' : 'events'}',
      if (stats.redeemableBonuses > 0)
        '${stats.redeemableBonuses} can claim a bonus',
    ].join(' · ');
    Widget number(String value, String label, [Color? color]) => Expanded(
          child: Column(
            children: [
              Text(value,
                  style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: color)),
              Text(label,
                  style:
                      const TextStyle(fontSize: 12, color: Colors.white60)),
            ],
          ),
        );
    return [
      const SmallTitle('Community'),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Row(
              children: [
                number('${stats.members}', 'Members'),
                number('+${stats.newMembersThisWeek}', 'This week',
                    Colors.greenAccent),
                number('${stats.onlineNow}', 'Online now'),
              ],
            ),
            if (extra.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(extra,
                  style:
                      const TextStyle(fontSize: 12, color: Colors.white60)),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _shortcuts() {
    final shortcuts = [
      if (widget.onAnnounce != null)
        (Icons.campaign_outlined, 'Announce', widget.onAnnounce!),
      if (widget.onFindMember != null)
        (Icons.search, 'Find member', widget.onFindMember!),
      if (widget.onAnalytics != null)
        (Icons.bar_chart, 'Analytics', widget.onAnalytics!),
    ];
    if (shortcuts.isEmpty) return [];
    return [
      const SmallTitle('Quick actions'),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            for (final (i, (icon, label, onTap)) in shortcuts.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: Material(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: [
                          Icon(icon, color: AppTheme.primaryLight),
                          const SizedBox(height: 8),
                          Text(label, style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _latest() {
    final activity = _activity;
    final rows = activity == null ? null : activityRows(activity);
    final shown = rows == null
        ? null
        : (_expanded ? rows : rows.take(3).toList());
    return [
      const SmallTitle('Latest'),
      if (_expanded) ...[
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
      ],
      if (shown == null)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (shown.isEmpty)
        const Panel(child: Text('No recent activity in this category.'))
      else
        for (final row in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                const Icon(Icons.circle, size: 8, color: AppTheme.primaryLight),
                const SizedBox(width: 12),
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
      if (!_expanded && (activity?.length ?? 0) > 0)
        Center(
          child: TextButton(
            onPressed: () => _changeActivity(expanded: true),
            child: const Text('See more'),
          ),
        ),
    ];
  }
}

/// A queue with nothing in it.
class _DoneRow extends StatelessWidget {
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;

  const _DoneRow({
    required this.title,
    required this.detail,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xFF1F3A30),
              child: Icon(Icons.check, size: 18, color: Colors.greenAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w500)),
                  Text(detail,
                      style: const TextStyle(
                          fontSize: 13, color: Colors.white60)),
                ],
              ),
            ),
            Text(action,
                style: const TextStyle(
                    color: AppTheme.primaryLight, fontWeight: FontWeight.w500)),
          ],
        ),
      );
}

class _Count extends StatelessWidget {
  final int value;
  final String label;
  final String? detail;
  final VoidCallback onTap;

  const _Count({
    required this.value,
    required this.label,
    required this.onTap,
    this.detail,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Text('$value',
                    style: GoogleFonts.outfit(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: value > 0 ? AppTheme.accent : Colors.white)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: const TextStyle(fontSize: 13)),
                      if (detail != null)
                        Text(detail!,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.white60)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
