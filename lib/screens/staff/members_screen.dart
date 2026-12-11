import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/member.dart';
import '../../services/members_api.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/panels.dart';
import 'member_screen.dart';

const _orderings = {
  'newest_joined': 'Newest joined',
  'oldest_joined': 'Oldest joined',
  'last_login_desc': 'Last login',
  'never_logged_in_first': 'Never logged in first',
  'name_asc': 'Name A–Z',
  'email_asc': 'Email A–Z',
  'needs_attention_first': 'Needs attention first',
};

/// Filter groups: query parameter → (title, value → label).
const _filterGroups = <String, (String, Map<String, String>)>{
  'user_type': (
    'Type',
    {'player': 'Players', 'agent': 'Agents', 'staff': 'Staff'}
  ),
  'active': ('Account', {'active': 'Active', 'inactive': 'Deactivated'}),
  'verified': (
    'Verification',
    {'verified': 'Verified', 'unverified': 'Not verified'}
  ),
  'login': ('Login', {'logged_in': 'Has logged in', 'never': 'Never logged in'}),
  'joined': ('Joined', {'7d': 'Last 7 days', '30d': 'Last 30 days'}),
  'status': ('Test accounts', {'test': 'Test users only'}),
};

/// Every member account, with search, filters and sorting.
class MembersScreen extends StatefulWidget {
  final MembersApi members;
  final RequestsApi requests;
  final SupportApi support;
  final int myId;

  const MembersScreen({
    super.key,
    required this.members,
    required this.requests,
    required this.support,
    required this.myId,
  });

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  Map<String, String> _filters = {};
  String _ordering = 'newest_joined';

  List<Member> _items = [];
  int _count = 0;
  bool _hasMore = false;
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

  Future<MemberPage> _fetch(int offset) => widget.members.list(
        filters: _filters,
        search: _search.text,
        ordering: _ordering,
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
        _count = page.count;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [];
        _hasMore = false;
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await _fetch(_items.length);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items, ...page.results];
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _chooseFilters() async {
    final chosen = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _filters),
    );
    if (chosen == null || !mounted) return;
    _filters = chosen;
    await _reload();
  }

  Future<void> _open(Member member) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MemberScreen(
          userId: member.id,
          myId: widget.myId,
          members: widget.members,
          requests: widget.requests,
          support: widget.support,
        ),
      ),
    );
    if (changed == true && mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final top = <Widget>[
      TextField(
        controller: _search,
        onChanged: (_) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 400), _reload);
        },
        decoration: const InputDecoration(
          isDense: true,
          hintText: 'Search name, email or Hi-Rollin ID',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          TextButton.icon(
            onPressed: _chooseFilters,
            icon: const Icon(Icons.filter_list, size: 18),
            label: Text(
                _filters.isEmpty ? 'Filters' : 'Filters (${_filters.length})'),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: PopupMenuButton<String>(
                color: AppTheme.surface,
                onSelected: (value) {
                  _ordering = value;
                  _reload();
                },
                itemBuilder: (_) => [
                  for (final entry in _orderings.entries)
                    PopupMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sort, size: 18, color: Colors.white70),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(_orderings[_ordering]!,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13)),
                    ),
                    const Icon(Icons.arrow_drop_down, color: Colors.white70),
                  ],
                ),
              ),
            ),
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
          child: Text('$_count ${_count == 1 ? 'member' : 'members'}',
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ),
        if (_items.isEmpty)
          const Panel(child: Text('No members match.')),
      ],
    ];
    final rows = _loading ? const <Member>[] : _items;
    final more = !_loading && _hasMore;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Members'),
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
          itemCount: top.length + rows.length + (more ? 1 : 0),
          itemBuilder: (context, index) {
            if (index < top.length) return top[index];
            final i = index - top.length;
            if (i < rows.length) {
              return _MemberTile(member: rows[i], onTap: () => _open(rows[i]));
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

class _MemberTile extends StatelessWidget {
  final Member member;
  final VoidCallback onTap;

  const _MemberTile({required this.member, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final seen = member.lastLogin;
    final details = [
      member.userType,
      if (!member.isActive) 'Deactivated',
      if (member.isTestUser) 'Test',
      seen == null ? 'never logged in' : 'seen ${shortAge(seen)}',
    ].join(' · ');
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      borderColor:
          member.isActive ? null : Colors.redAccent.withValues(alpha: 0.5),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppTheme.primary,
            child: Text(
              member.displayName.isEmpty
                  ? '?'
                  : member.displayName[0].toUpperCase(),
              style: const TextStyle(color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(member.displayName,
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    if (member.isVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified,
                          size: 15, color: Colors.lightBlueAccent),
                    ],
                  ],
                ),
                Text(member.email,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, color: Colors.white70)),
                Text(details,
                    style: const TextStyle(
                        fontSize: 11, color: Colors.white38)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  final Map<String, String> initial;

  const _FilterSheet({required this.initial});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Map<String, String> _filters = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final group in _filterGroups.entries) ...[
              SectionTitle(group.value.$1),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in group.value.$2.entries)
                    ChoiceChip(
                      label: Text(option.value),
                      selected: _filters[group.key] == option.key,
                      selectedColor: AppTheme.primary,
                      labelStyle: const TextStyle(color: Colors.white),
                      showCheckmark: false,
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _filters[group.key] = option.key;
                        } else {
                          _filters.remove(group.key);
                        }
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(_filters.clear),
                  child: const Text('Clear all'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _filters),
                  child: const Text('Show members'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
