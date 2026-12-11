import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/staff_request.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/panels.dart';
import 'request_detail_screen.dart';

const _sources = {
  '': 'All',
  'login_streak': 'Streak',
  'scratch_bonus': 'Scratch',
  'win_bonus': 'Win',
  'points': 'Points',
};

/// Confirms and sends a review made straight from a list. Returns true if
/// something was sent, so the list should reload.
Future<bool> reviewFromList(BuildContext context, RequestsApi requests,
    StaffRequest request, String action) async {
  // Keep any note already on the request. Rejecting asks for a new reason.
  final note = await confirmReview(context, request, action,
      note: action == 'rejected' ? '' : request.staffNote);
  if (note == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await requests.review(request, action, note);
    messenger.showSnackBar(SnackBar(content: Text('Request $action')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
  }
  return true;
}

/// The queue of redemption requests waiting for staff.
class RequestsScreen extends StatefulWidget {
  final RequestsApi requests;
  final SupportApi support;

  /// The filters it opens with.
  final String initialStatus;
  final String initialSource;

  const RequestsScreen({
    super.key,
    required this.requests,
    required this.support,
    this.initialStatus = 'pending',
    this.initialSource = '',
  });

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  late String _status = widget.initialStatus;
  late String _source = widget.initialSource;
  bool _newestFirst = false;
  bool _searching = false;

  List<StaffRequest> _items = [];
  RequestPage? _page;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  /// Replies to an older request are ignored.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<RequestPage> _fetch(int offset) => widget.requests.list(
        status: _status,
        source: _source,
        search: _search.text,
        newestFirst: _newestFirst,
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
        _page = page;
        _items = page.results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [];
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final offset = _page?.nextOffset;
    if (offset == null || _loadingMore) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetch(offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        _page = page;
        _items = [..._items, ...page.results];
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _reload);
  }

  Future<void> _open(StaffRequest request) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RequestDetailScreen(
          request: request,
          requests: widget.requests,
          support: widget.support,
        ),
      ),
    );
    if (changed == true && mounted) await _reload();
  }

  void _setStatus(String status) {
    _status = status;
    _reload();
  }

  Future<void> _review(StaffRequest request, String action) async {
    if (await reviewFromList(context, widget.requests, request, action) &&
        mounted) {
      await _reload();
    }
  }

  void _toggleSearch() {
    _debounce?.cancel();
    final hadText = _search.text.trim().isNotEmpty;
    setState(() {
      _searching = !_searching;
      _search.clear();
    });
    if (hadText) _reload();
  }

  Future<void> _chooseFilters() async {
    final counts = _page?.counts;
    final chosen = await showModalBottomSheet<(String, bool)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SmallTitle('Type'),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in _sources.entries)
                    _chip(
                      [
                        entry.value,
                        if (counts != null)
                          '${entry.key.isEmpty ? counts.needsAction : counts.bySource[entry.key] ?? 0}',
                      ].join(' '),
                      _source == entry.key,
                      () => Navigator.pop(context, (entry.key, _newestFirst)),
                    ),
                ],
              ),
              const SmallTitle('Order'),
              Wrap(
                spacing: 8,
                children: [
                  _chip('Oldest first', !_newestFirst,
                      () => Navigator.pop(context, (_source, false))),
                  _chip('Newest first', _newestFirst,
                      () => Navigator.pop(context, (_source, true))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    _source = chosen.$1;
    _newestFirst = chosen.$2;
    await _reload();
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: AppTheme.primary,
        labelStyle: const TextStyle(color: Colors.white),
        showCheckmark: false,
        onSelected: (_) => onTap(),
      );

  /// To review, To pay, Done.
  Widget _tabs() {
    final counts = _page?.counts;
    Widget tab(String label, bool selected, String status) => Expanded(
          child: Material(
            color: selected ? AppTheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _setStatus(status),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.normal,
                          color: selected ? Colors.white : Colors.white70)),
                ),
              ),
            ),
          ),
        );
    String counted(String label, int? n) => n == null ? label : '$label $n';
    final done = _status == 'completed' || _status == 'rejected';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: AppTheme.surface, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          tab(counted('To review', counts?.pending), _status == 'pending',
              'pending'),
          tab(counted('To pay', counts?.approved), _status == 'approved',
              'approved'),
          tab('Done', done, 'completed'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final done = _status == 'completed' || _status == 'rejected';
    final unfiltered = _source.isEmpty && _search.text.trim().isEmpty;
    final top = <Widget>[
      _tabs(),
      if (_searching)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _search,
            autofocus: true,
            onChanged: _searchChanged,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Search name, email or Hi-Rollin ID',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
      if (done || _source.isNotEmpty || _newestFirst)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 8,
            children: [
              if (done) ...[
                _chip('Completed', _status == 'completed',
                    () => _setStatus('completed')),
                _chip('Rejected', _status == 'rejected',
                    () => _setStatus('rejected')),
              ],
              if (_source.isNotEmpty)
                InputChip(
                  label: Text(_sources[_source] ?? _source),
                  onDeleted: () {
                    _source = '';
                    _reload();
                  },
                ),
              if (_newestFirst)
                InputChip(
                  label: const Text('Newest first'),
                  onDeleted: () {
                    _newestFirst = false;
                    _reload();
                  },
                ),
            ],
          ),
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
      else if (_items.isEmpty)
        Panel(
          child: Text(
            !unfiltered
                ? 'No matching requests.'
                : switch (_status) {
                    'pending' => 'All caught up. Nothing to review.',
                    'approved' => 'Nothing to pay out.',
                    'completed' => 'No completed requests yet.',
                    _ => 'No rejected requests.',
                  },
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60),
          ),
        ),
    ];
    final rows = _loading ? const <StaffRequest>[] : _items;
    final hasMore = !_loading && page?.nextOffset != null;
    final awaiting = page?.counts.amountAwaiting ?? 0;
    final showTotal = !_loading && !hasMore && !done && awaiting > 0;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Requests'),
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close : Icons.search),
            tooltip: _searching ? 'Close search' : 'Search requests',
            onPressed: _toggleSearch,
          ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            tooltip: 'Filter and sort',
            onPressed: _chooseFilters,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        color: AppTheme.accent,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount:
              top.length + rows.length + (hasMore || showTotal ? 1 : 0),
          itemBuilder: (context, index) {
            if (index < top.length) return top[index];
            final i = index - top.length;
            if (i < rows.length) {
              return RequestCard(
                request: rows[i],
                onTap: () => _open(rows[i]),
                onReview: (action) => _review(rows[i], action),
              );
            }
            if (hasMore) {
              return Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(_loadingMore ? 'Loading...' : 'Load more'),
                ),
              );
            }
            return Text(
              '\$${awaiting.toStringAsFixed(2)} waiting to be paid out',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.white60),
            );
          },
        ),
      ),
    );
  }
}

/// A request with its review buttons on it.
class RequestCard extends StatelessWidget {
  final StaffRequest request;
  final VoidCallback onTap;

  /// Called with `approved`, `rejected` or `completed`.
  final void Function(String action) onReview;

  const RequestCard({
    super.key,
    required this.request,
    required this.onTap,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final created = request.createdAt;
    final open = request.isPending || request.isApproved;
    final details = [
      request.sourceLabel,
      if (!open) request.statusLabel,
      if (created != null)
        open ? 'waiting ${shortAge(created)}' : shortAge(created),
    ].join(' · ');
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12));

    return Panel(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(request.username,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(details,
                        style: const TextStyle(
                            fontSize: 13, color: Colors.white60)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(request.amountText,
                  style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.accent)),
            ],
          ),
          ..._facts(),
          if (request.isPending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => onReview('rejected'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFF9C9C),
                      side: const BorderSide(color: Color(0xFF6B3340)),
                      minimumSize: const Size.fromHeight(44),
                      shape: shape,
                    ),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => onReview('approved'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44), shape: shape),
                    child: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ] else if (request.isApproved) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => onReview('completed'),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44), shape: shape),
              child: const Text('Complete payout'),
            ),
          ],
        ],
      ),
    );
  }

  /// What staff check before deciding.
  List<Widget> _facts() {
    Widget line(String text, [Color color = Colors.white70, IconData? icon]) =>
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(text, style: TextStyle(fontSize: 13, color: color)),
              ),
            ],
          ),
        );

    final days = request.loginDays.length;
    final complete = request.consecutive && days >= request.targetDays;
    return [
      if (request.source == 'login_streak')
        complete
            ? line('$days of ${request.targetDays} days verified',
                const Color(0xFF8CF0BC), Icons.check)
            : line(
                '$days of ${request.targetDays} days verified, needs review',
                AppTheme.accent,
                Icons.warning_amber),
      if (request.kind == 'points' && request.pointsAmount != null)
        line('${request.pointsAmount} points redeemed'),
      if (request.hiRollinUsername.isNotEmpty)
        line('Hi-Rollin: ${request.hiRollinUsername}'),
    ];
  }
}

class RequestTile extends StatelessWidget {
  final StaffRequest request;
  final VoidCallback onTap;

  const RequestTile({super.key, required this.request, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final created = request.createdAt;
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppTheme.primary,
            child: Text(
              request.username.isEmpty
                  ? '?'
                  : request.username[0].toUpperCase(),
              style: const TextStyle(color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.username,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  [
                    request.sourceLabel,
                    request.statusLabel,
                    if (created != null) shortAge(created),
                  ].join(' · '),
                  style:
                      const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(request.amountText,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: AppTheme.accent)),
        ],
      ),
    );
  }
}
