import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/member.dart';
import '../../services/insights_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';

const _groups = {
  '': 'All',
  'redemptions': 'Redemptions',
  'users': 'Users',
  'announcements': 'Announcements',
  'posts': 'Posts',
};

/// Everything staff have done, newest first.
class ActivityLogScreen extends StatefulWidget {
  final InsightsApi insights;

  const ActivityLogScreen({super.key, required this.insights});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _group = '';
  String _actor = '';
  DateTimeRange? _dates;
  List<String> _staff = [];

  List<AuditEntry> _items = [];
  int _total = 0;
  int? _next;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  /// Replies to an older request are ignored.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
    _loadStaff();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadStaff() async {
    try {
      final names = await widget.insights.staffNames();
      if (mounted) setState(() => _staff = names);
    } catch (e) {
      // The log still works without the person filter.
      debugPrint('Could not load staff list: $e');
    }
  }

  Future<({List<AuditEntry> results, int total, int? nextOffset})> _fetch(
          int offset) =>
      widget.insights.activity(
        group: _group,
        actor: _actor,
        search: _search.text,
        from: _dates?.start,
        to: _dates?.end,
        offset: offset,
      );

  Future<void> _reload() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      final page = await _fetch(0);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.results;
        _total = page.total;
        _next = page.nextOffset;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [];
        _next = null;
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final offset = _next;
    if (offset == null || _loadingMore) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetch(offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items, ...page.results];
        _next = page.nextOffset;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _dates,
      firstDate: DateTime(2024),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    _dates = picked;
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final day = DateFormat('MMM d');
    final when = DateFormat('MMM d, y · h:mm a');
    final dates = _dates;
    final top = <Widget>[
      TextField(
        controller: _search,
        onChanged: (_) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 400), _reload);
        },
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'Search the log',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final group in _groups.entries)
            ChoiceChip(
              label: Text(group.value),
              selected: _group == group.key,
              selectedColor: AppTheme.primary,
              labelStyle: const TextStyle(color: Colors.white),
              showCheckmark: false,
              onSelected: (_) {
                _group = group.key;
                _reload();
              },
            ),
        ],
      ),
      Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PopupMenuButton<String>(
            color: AppTheme.surface,
            tooltip: 'Staff member',
            onSelected: (name) {
              _actor = name;
              _reload();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('Anyone')),
              for (final name in _staff)
                PopupMenuItem(value: name, child: Text(name)),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_outline,
                      size: 18, color: Colors.white70),
                  const SizedBox(width: 6),
                  Text(_actor.isEmpty ? 'Anyone' : _actor),
                  const Icon(Icons.arrow_drop_down, color: Colors.white70),
                ],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: _pickDates,
            icon: const Icon(Icons.date_range, size: 18),
            label: Text(dates == null
                ? 'Any date'
                : '${day.format(dates.start)} – ${day.format(dates.end)}'),
          ),
          if (dates != null)
            IconButton(
              icon: const Icon(Icons.clear, size: 18),
              tooltip: 'Clear dates',
              onPressed: () {
                _dates = null;
                _reload();
              },
            ),
        ],
      ),
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null)
        Panel(
          borderColor: Colors.redAccent,
          child: Column(
            children: [
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _reload, child: const Text('Retry')),
            ],
          ),
        )
      else ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('$_total ${_total == 1 ? 'action' : 'actions'}',
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ),
        if (_items.isEmpty) const Panel(child: Text('No actions match.')),
      ],
    ];
    final rows = _loading ? const <AuditEntry>[] : _items;
    final more = !_loading && _next != null;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Activity log')),
      body: RefreshIndicator(
        onRefresh: _reload,
        color: AppTheme.accent,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: top.length + rows.length + (more ? 1 : 0),
          itemBuilder: (context, index) {
            if (index < top.length) return top[index];
            final i = index - top.length;
            if (i >= rows.length) {
              return Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(_loadingMore ? 'Loading...' : 'Load more'),
                ),
              );
            }
            final entry = rows[i];
            return Panel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${entry.actor} · ${entry.action}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text([
                    if (entry.target.isNotEmpty) entry.target,
                    if (entry.detail.isNotEmpty) entry.detail,
                  ].join(' — ')),
                  if (entry.createdAt case final at?)
                    Text(when.format(at.toLocal()),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white60)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
