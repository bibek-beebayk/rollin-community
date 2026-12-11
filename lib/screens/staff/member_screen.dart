import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../models/member.dart';
import '../../models/staff_request.dart';
import '../../models/support.dart';
import '../../services/members_api.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/desk_sort.dart';
import '../../widgets/panels.dart';
import 'request_detail_screen.dart';
import 'requests_screen.dart';

String _date(DateTime? date) =>
    date == null ? 'Never' : DateFormat('MMM d, y').format(date.toLocal());

/// Everything staff can see and do for one member. Pops `true` if the account
/// was changed.
class MemberScreen extends StatefulWidget {
  final int userId;
  final int myId;
  final MembersApi members;
  final RequestsApi requests;
  final SupportApi support;

  const MemberScreen({
    super.key,
    required this.userId,
    required this.myId,
    required this.members,
    required this.requests,
    required this.support,
  });

  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> {
  MemberDetail? _member;
  String? _error;
  bool _busy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final member = await widget.support.member(widget.userId);
      if (mounted) {
        setState(() {
          _member = member;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _change(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      messenger.showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _confirm(String title, String body, String button) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(button),
          ),
        ],
      ),
    );
    return result == true && mounted;
  }

  Future<void> _deactivate(MemberDetail member) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _DeactivateDialog(username: member.username),
    );
    if (reason == null || !mounted) return;
    await _change(() => widget.members.deactivate(member.id, reason),
        '${member.username} was deactivated');
  }

  Future<void> _reactivate(MemberDetail member) async {
    if (!await _confirm('Reactivate ${member.username}?',
        'This restores login access for this account.', 'Reactivate')) {
      return;
    }
    await _change(() => widget.members.reactivate(member.id),
        '${member.username} was reactivated');
  }

  Future<void> _toggleTest(MemberDetail member) async {
    final on = !member.isTestUser;
    if (!await _confirm(
      on ? 'Mark as test user?' : 'Remove test user flag?',
      on
          ? 'Test users are kept to the test support rooms.'
          : 'This user will return to the normal community rooms.',
      on ? 'Mark as test' : 'Remove flag',
    )) {
      return;
    }
    await _change(() => widget.members.setTestUser(member.id, on),
        on ? 'Marked as test user' : 'Test user flag removed');
  }

  Future<void> _openRequest(StaffRequest request) async {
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
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final member = _member;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            title: Text(member?.username ?? 'Member'),
            actions: [if (member != null) _menu(member)],
            bottom: member == null
                ? null
                : const TabBar(
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white60,
                    indicatorColor: AppTheme.accent,
                    tabs: [
                      Tab(text: 'Overview'),
                      Tab(text: 'Requests'),
                      Tab(text: 'History'),
                      Tab(text: 'Notes'),
                    ],
                  ),
          ),
          body: member == null
              ? Center(
                  child: _error == null
                      ? const CircularProgressIndicator()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            TextButton(
                                onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                )
              : TabBarView(
                  children: [
                    _overview(member),
                    _RequestsTab(
                      // Reloads after a request is reviewed.
                      key: ValueKey(member.pendingRequests),
                      load: (offset) =>
                          widget.members.requests(member.id, offset: offset),
                      onOpen: _openRequest,
                    ),
                    _history(member),
                    _NotesTab(members: widget.members, userId: member.id),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _menu(MemberDetail member) {
    // The server refuses to deactivate yourself or another staff account.
    final canDeactivate =
        member.id != widget.myId && member.userType != 'staff';
    return PopupMenuButton<String>(
      color: AppTheme.surface,
      enabled: !_busy,
      tooltip: 'Account actions',
      onSelected: (value) {
        switch (value) {
          case 'test':
            _toggleTest(member);
          case 'deactivate':
            _deactivate(member);
          case 'reactivate':
            _reactivate(member);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'test',
          child: Text(
              member.isTestUser ? 'Remove test user' : 'Mark as test user'),
        ),
        if (!member.isActive)
          const PopupMenuItem(
              value: 'reactivate', child: Text('Reactivate account'))
        else if (canDeactivate)
          const PopupMenuItem(
            value: 'deactivate',
            child: Text('Deactivate account',
                style: TextStyle(color: Colors.redAccent)),
          ),
      ],
    );
  }

  Widget _overview(MemberDetail member) {
    final hiRollin = member.hiRollinUsername;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(member.email, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _Tag(member.userType),
              _Tag(member.isActive ? 'Active' : 'Deactivated',
                  color: member.isActive
                      ? Colors.greenAccent
                      : Colors.redAccent),
              if (member.isVerified)
                const _Tag('Verified', color: Colors.lightBlueAccent),
              if (member.isTestUser)
                const _Tag('Test user', color: AppTheme.accent),
            ],
          ),
          const SectionTitle('Account'),
          Panel(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Fact('Hi-Rollin username',
                          hiRollin ?? 'Not recorded yet'),
                    ),
                    if (hiRollin != null)
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        tooltip: 'Copy username',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: hiRollin));
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Copied')));
                        },
                      ),
                  ],
                ),
                _Fact('Joined', _date(member.joined)),
                _Fact('Last login', _date(member.lastLogin)),
                _Fact('Email marketing',
                    member.emailOptIn ? 'Opted in' : 'Opted out'),
                _Fact('Account ID', '#${member.id}'),
              ],
            ),
          ),
          const SectionTitle('Login streak'),
          Panel(
            child: Column(
              children: [
                ProgressBar(member.streakTarget == 0
                    ? 0
                    : member.currentStreak / member.streakTarget),
                const SizedBox(height: 8),
                _Fact('Current streak',
                    '${member.currentStreak} / ${member.streakTarget} days'),
                _Fact('Receivable bonus',
                    '\$${member.receivableBonus.toStringAsFixed(2)}'),
              ],
            ),
          ),
          const SectionTitle('Rewards'),
          Panel(
            child: Column(
              children: [
                _Fact('Lifetime paid',
                    '\$${member.lifetimePaid.toStringAsFixed(2)}'),
                _Fact('Paid requests', '${member.paidRequests}'),
                _Fact('Pending', '${member.pendingRequests}'),
                _Fact('Approved', '${member.approvedRequests}'),
                _Fact('Rejected', '${member.rejectedRequests}'),
                _Fact(
                    'Average approval time',
                    member.hoursToApprove == null
                        ? '—'
                        : '${member.hoursToApprove}h'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _history(MemberDetail member) => AsyncView<List<AuditEntry>>(
        load: () => widget.members.history(member.username),
        builder: (context, entries, _) => [
          if (entries.isEmpty)
            const Panel(
                child: Text('No recorded staff actions for this member.')),
          for (final entry in entries)
            Panel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${entry.actor} · ${entry.action}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text([
                    entry.target,
                    if (entry.detail.isNotEmpty) entry.detail,
                  ].join(' — ')),
                  if (entry.createdAt case final at?)
                    Text(shortAge(at),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white60)),
                ],
              ),
            ),
        ],
      );
}

class _RequestsTab extends StatefulWidget {
  final Future<({List<StaffRequest> results, int? nextOffset})> Function(
      int offset) load;
  final void Function(StaffRequest request) onOpen;

  const _RequestsTab({super.key, required this.load, required this.onOpen});

  @override
  State<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<_RequestsTab> {
  final List<StaffRequest> _items = [];
  int? _next = 0;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadNext();
  }

  Future<void> _loadNext() async {
    final offset = _next;
    if (offset == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.load(offset);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.results);
        _next = page.nextOffset;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          for (final request in _items)
            RequestTile(request: request, onTap: () => widget.onOpen(request)),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null) ...[
            Text(_error!, textAlign: TextAlign.center),
            TextButton(onPressed: _loadNext, child: const Text('Retry')),
          ] else if (_items.isEmpty)
            const Panel(
                child: Text('No redemption requests for this member.'))
          else if (_next != null)
            TextButton(onPressed: _loadNext, child: const Text('Load more')),
        ],
      );
}

class _NotesTab extends StatefulWidget {
  final MembersApi members;
  final int userId;

  const _NotesTab({required this.members, required this.userId});

  @override
  State<_NotesTab> createState() => _NotesTabState();
}

/// Kept alive so a half-written note survives switching tabs.
class _NotesTabState extends State<_NotesTab>
    with AutomaticKeepAliveClientMixin {
  final _draft = TextEditingController();
  List<StaffNote>? _notes;
  String? _error;
  bool _saving = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final notes = await widget.members.notes(widget.userId);
      if (mounted) {
        setState(() {
          _notes = notes;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _save() async {
    final body = _draft.text.trim();
    if (body.isEmpty || _saving) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await widget.members.addNote(widget.userId, body);
      _draft.clear();
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final notes = _notes;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        TextField(
          controller: _draft,
          maxLines: 3,
          maxLength: 1000,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
              hintText: 'Add a note only staff can see'),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving || _draft.text.trim().isEmpty ? null : _save,
            child: Text(_saving ? 'Saving...' : 'Save note'),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null) ...[
          Text(_error!, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ] else if (notes == null)
          const Center(child: CircularProgressIndicator())
        else if (notes.isEmpty)
          const Panel(child: Text('No notes yet.'))
        else
          for (final note in notes)
            Panel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      note.author,
                      if (note.createdAt case final at?) shortAge(at),
                    ].join(' · '),
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  const SizedBox(height: 4),
                  Text(note.body),
                ],
              ),
            ),
      ],
    );
  }
}

class _DeactivateDialog extends StatefulWidget {
  final String username;

  const _DeactivateDialog({required this.username});

  @override
  State<_DeactivateDialog> createState() => _DeactivateDialogState();
}

class _DeactivateDialogState extends State<_DeactivateDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        scrollable: true,
        title: Text('Deactivate ${widget.username}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This signs them out and blocks new logins.'),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLines: 3,
              maxLength: 255,
              onChanged: (_) => setState(() {}),
              decoration:
                  const InputDecoration(labelText: 'Reason (required)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _reason.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, _reason.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Deactivate'),
          ),
        ],
      );
}

class _Tag extends StatelessWidget {
  final String text;
  final Color? color;

  const _Tag(this.text, {this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color ?? Colors.white38),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 12, color: color ?? Colors.white70)),
      );
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;

  const _Fact(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(label, style: const TextStyle(color: Colors.white60)),
            const SizedBox(width: 12),
            Expanded(child: Text(value, textAlign: TextAlign.end)),
          ],
        ),
      );
}
