import 'package:flutter/material.dart';
import '../../models/content.dart';
import '../../services/content_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/staff_dialogs.dart';
import 'announcement_editor_screen.dart';

const _statuses = {
  'all': 'All',
  'live': 'Live',
  'scheduled': 'Scheduled',
  'draft': 'Drafts',
  'expired': 'Expired',
};

/// Every announcement, including drafts and scheduled ones.
class AnnouncementsManageScreen extends StatefulWidget {
  final ContentApi content;

  const AnnouncementsManageScreen({super.key, required this.content});

  @override
  State<AnnouncementsManageScreen> createState() =>
      _AnnouncementsManageScreenState();
}

class _AnnouncementsManageScreenState
    extends State<AnnouncementsManageScreen> {
  List<StaffAnnouncement>? _items;
  String? _error;
  String _status = 'all';
  String _search = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.content.announcements();
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _edit([StaffAnnouncement? item]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AnnouncementEditorScreen(
            content: widget.content, announcement: item),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _act(StaffAnnouncement item, String action) async {
    final content = widget.content;
    switch (action) {
      case 'edit':
        await _edit(item);
      case 'publish':
        final ok = await confirmAction(
          context,
          title: 'Publish now?',
          message: item.willNotify
              ? '"${item.title}" will go live and members will be notified.'
              : '"${item.title}" will go live.',
          button: 'Publish',
        );
        if (ok && mounted) {
          await _run(() => content.announcementAction(item.id, 'publish'),
              'Published');
        }
      case 'unpublish':
        final ok = await confirmAction(
          context,
          title: 'Unpublish?',
          message: '"${item.title}" will become a draft.',
          button: 'Unpublish',
        );
        if (ok && mounted) {
          await _run(() => content.announcementAction(item.id, 'unpublish'),
              'Moved to drafts');
        }
      case 'duplicate':
        await _run(() => content.announcementAction(item.id, 'duplicate'),
            'Copy saved as a draft');
      case 'pin':
        await _run(
            () => content.setAnnouncementPinned(item.id, !item.isPinned),
            item.isPinned ? 'Unpinned' : 'Pinned');
      case 'delete':
        final ok = await confirmAction(
          context,
          title: 'Delete announcement?',
          message: '"${item.title}" will be removed for good.',
          button: 'Delete',
          danger: true,
        );
        if (ok && mounted) {
          await _run(() => content.deleteAnnouncement(item.id), 'Deleted');
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final query = _search.trim().toLowerCase();
    final shown = (items ?? const <StaffAnnouncement>[])
        .where((a) =>
            (_status == 'all' || a.status == _status) &&
            (query.isEmpty ||
                '${a.title} ${a.summary}'.toLowerCase().contains(query)))
        .toList();
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Announcements')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      body: items == null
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
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.accent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  TextField(
                    onChanged: (value) => setState(() => _search = value),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search announcements',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final status in _statuses.entries)
                        ChoiceChip(
                          label: Text(status.value),
                          selected: _status == status.key,
                          selectedColor: AppTheme.primary,
                          labelStyle: const TextStyle(color: Colors.white),
                          showCheckmark: false,
                          onSelected: (_) =>
                              setState(() => _status = status.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    const Panel(child: Text('No announcements here.')),
                  for (final item in shown) _tile(item),
                ],
              ),
            ),
    );
  }

  Widget _tile(StaffAnnouncement item) {
    final color = switch (item.status) {
      'live' => Colors.greenAccent,
      'scheduled' => Colors.lightBlueAccent,
      'expired' => Colors.redAccent,
      _ => Colors.white60,
    };
    final details = [
      audiences[item.audience] ?? item.audience,
      announcementCategories[item.category] ?? item.category,
      if (item.priority != 'normal') priorities[item.priority] ?? item.priority,
      if (item.isPinned) 'Pinned',
    ].join(' · ');
    return Panel(
      onTap: () => _edit(item),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              PopupMenuButton<String>(
                color: AppTheme.surface,
                enabled: !_busy,
                tooltip: 'Actions',
                onSelected: (action) => _act(item, action),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (item.status == 'draft' || item.status == 'scheduled')
                    const PopupMenuItem(
                        value: 'publish', child: Text('Publish now')),
                  if (item.status != 'draft')
                    const PopupMenuItem(
                        value: 'unpublish', child: Text('Unpublish')),
                  PopupMenuItem(
                      value: 'pin',
                      child: Text(item.isPinned ? 'Unpin' : 'Pin')),
                  const PopupMenuItem(
                      value: 'duplicate', child: Text('Duplicate')),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete',
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                ],
              ),
            ],
          ),
          Text(_statuses[item.status] == 'Drafts'
              ? 'Draft'
              : _statuses[item.status] ?? item.status,
              style: TextStyle(color: color, fontSize: 13)),
          const SizedBox(height: 4),
          Text(details,
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
          if (item.status != 'draft' && item.status != 'scheduled')
            Text('Read by ${item.readCount} of ${item.audienceSize}',
                style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ],
      ),
    );
  }
}
