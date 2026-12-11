import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/staff_request.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/panels.dart';
import 'request_detail_screen.dart';

const _statuses = {
  'needs_action': 'Needs action',
  'pending': 'Pending',
  'approved': 'Approved',
  'completed': 'Completed',
  'rejected': 'Rejected',
};

const _sources = {
  '': 'All',
  'login_streak': 'Streak',
  'scratch_bonus': 'Scratch',
  'win_bonus': 'Win',
  'points': 'Points',
};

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
    this.initialStatus = 'needs_action',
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

  Widget _summary(RequestPage page) {
    final counts = page.counts;
    final oldest = page.oldestWaiting;
    Widget stat(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(value,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              Text(label,
                  style:
                      const TextStyle(fontSize: 11, color: Colors.white60)),
            ],
          ),
        );
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(
        children: [
          stat('Pending', '${counts.pending}'),
          stat('Approved', '${counts.approved}'),
          stat('To pay out', '\$${counts.amountAwaiting.toStringAsFixed(2)}'),
          stat('Oldest', oldest == null ? '—' : shortAge(oldest)),
        ],
      ),
    );
  }

  Widget _chips(Map<String, String> options, String selected,
      void Function(String) onSelected,
      {int? Function(String id)? count}) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in options.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text([
                  entry.value,
                  if (count?.call(entry.key) case final n?) '$n',
                ].join(' ')),
                selected: selected == entry.key,
                selectedColor: AppTheme.primary,
                labelStyle: const TextStyle(color: Colors.white),
                showCheckmark: false,
                onSelected: (_) {
                  onSelected(entry.key);
                  _reload();
                },
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final counts = page?.counts;
    final top = <Widget>[
      if (page != null) _summary(page),
      _chips(_statuses, _status, (id) => _status = id),
      _chips(
        _sources,
        _source,
        (id) => _source = id,
        count: (id) => counts == null
            ? null
            : (id.isEmpty ? counts.needsAction : counts.bySource[id] ?? 0),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _search,
        onChanged: _searchChanged,
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'Search name, email or Hi-Rollin ID',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () {
            _newestFirst = !_newestFirst;
            _reload();
          },
          icon: const Icon(Icons.swap_vert, size: 18),
          label: Text(_newestFirst ? 'Newest first' : 'Oldest first'),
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
            _status == 'needs_action' &&
                    _source.isEmpty &&
                    _search.text.trim().isEmpty
                ? 'Queue is clear. Nothing needs action.'
                : 'No matching requests.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60),
          ),
        ),
    ];
    final rows = _loading ? const <StaffRequest>[] : _items;
    final hasMore = !_loading && page?.nextOffset != null;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Requests'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _reload,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        color: AppTheme.accent,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: top.length + rows.length + (hasMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index < top.length) return top[index];
            final i = index - top.length;
            if (i < rows.length) {
              return RequestTile(
                  request: rows[i], onTap: () => _open(rows[i]));
            }
            return Center(
              child: TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Loading...' : 'Load more'),
              ),
            );
          },
        ),
      ),
    );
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
