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

  /// One-tap versions of the most used filters.
  Widget _quick(String label, String? key, String value) {
    final selected = key == null ? _filters.isEmpty : _filters[key] == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: AppTheme.primary,
        labelStyle: const TextStyle(color: Colors.white),
        showCheckmark: false,
        shape: const StadiumBorder(),
        side: const BorderSide(color: Color(0xFF3A3952)),
        onSelected: (_) {
          if (key == null) {
            _filters = {};
          } else if (selected) {
            _filters = {..._filters}..remove(key);
          } else {
            _filters = {..._filters, key: value};
          }
          _reload();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = <Widget>[
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _reload);
              },
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search members',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Filters',
            onPressed: _chooseFilters,
            icon: Badge(
              isLabelVisible: _filters.isNotEmpty,
              label: Text('${_filters.length}'),
              child: const Icon(Icons.filter_list),
            ),
          ),
          PopupMenuButton<String>(
            color: AppTheme.surface,
            icon: const Icon(Icons.sort),
            tooltip: 'Sort',
            initialValue: _ordering,
            onSelected: (value) {
              _ordering = value;
              _reload();
            },
            itemBuilder: (_) => [
              for (final entry in _orderings.entries)
                PopupMenuItem(value: entry.key, child: Text(entry.value)),
            ],
          ),
        ],
      ),
      const SizedBox(height: 4),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _quick('All', null, ''),
            _quick('New this week', 'joined', '7d'),
            _quick('Never logged in', 'login', 'never'),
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
        const Panel(child: Text('No members match.')),
    ];
    final rows = _loading ? const <Member>[] : _items;
    final more = !_loading && _hasMore;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('Members'),
            if (!_loading && _error == null) ...[
              const SizedBox(width: 10),
              Text('$_count',
                  style:
                      const TextStyle(fontSize: 14, color: Colors.white60)),
            ],
          ],
        ),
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

  /// The one thing worth knowing at a glance, with its colours.
  (String, Color, Color) get _tag {
    const plain = (Color(0xFFD4D3E0), Color(0xFF26263A));
    const purple = (Color(0xFFE0CBFF), Color(0xFF3B2A5C));
    if (!member.isActive) {
      return ('Deactivated', const Color(0xFFFFB0B0), const Color(0xFF43202A));
    }
    if (member.isTestUser) {
      return ('Test', const Color(0xFFFFE680), const Color(0xFF332B14));
    }
    return switch (member.userType) {
      'agent' => ('Agent', purple.$1, purple.$2),
      'staff' => ('Staff', purple.$1, purple.$2),
      _ => ('Player', plain.$1, plain.$2),
    };
  }

  @override
  Widget build(BuildContext context) {
    final seen = member.lastLogin;
    final (tag, ink, fill) = _tag;
    final login = seen == null
        ? 'Never logged in'
        : (shortAge(seen) == 'now'
            ? 'Logged in just now'
            : 'Logged in ${shortAge(seen)} ago');
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFF24233A))),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: const Color(0xFF3B2A5C),
              child: Text(
                member.displayName.isEmpty
                    ? '?'
                    : member.displayName[0].toUpperCase(),
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(member.displayName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                      if (member.isVerified) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.verified,
                            size: 15, color: Colors.lightBlueAccent),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(login,
                      style: const TextStyle(
                          fontSize: 13, color: Colors.white60)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: fill, borderRadius: BorderRadius.circular(8)),
              child: Text(tag,
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600, color: ink)),
            ),
          ],
        ),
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
