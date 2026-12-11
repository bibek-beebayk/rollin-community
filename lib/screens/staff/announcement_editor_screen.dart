import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/content.dart';
import '../../services/content_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/staff_dialogs.dart';

enum _Publish { now, schedule, draft }

/// Writes a new announcement, or edits [announcement]. Pops `true` once saved.
class AnnouncementEditorScreen extends StatefulWidget {
  final ContentApi content;
  final StaffAnnouncement? announcement;

  const AnnouncementEditorScreen(
      {super.key, required this.content, this.announcement});

  @override
  State<AnnouncementEditorScreen> createState() =>
      _AnnouncementEditorScreenState();
}

class _AnnouncementEditorScreenState extends State<AnnouncementEditorScreen> {
  late final StaffAnnouncement? _old = widget.announcement;
  late final _title = TextEditingController(text: _old?.title);
  late final _summary = TextEditingController(text: _old?.summary);
  late final _body = TextEditingController(text: _old?.text);
  late String _category = _old?.category ?? 'general';
  late String _audience = _old?.audience ?? 'all';
  late String _priority = _old?.priority ?? 'normal';
  late bool _pinned = _old?.isPinned ?? false;
  late bool _notify = _old?.notifyOnPublish ?? false;
  late _Publish _publish = _old == null
      ? _Publish.now
      : !_old.isPublished
          ? _Publish.draft
          : _old.status == 'scheduled'
              ? _Publish.schedule
              : _Publish.now;
  late DateTime? _scheduledAt =
      _old?.status == 'scheduled' ? _old?.publishedAt?.toLocal() : null;
  late DateTime? _expiresAt = _old?.expiresAt?.toLocal();
  String? _coverPath;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _body.dispose();
    super.dispose();
  }

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<DateTime?> _pickDateTime(DateTime? current) async {
    final now = DateTime.now();
    final start = current ?? now.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: start.isBefore(now) ? start : now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(start));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _pickCover() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = picked?.files.single.path;
    if (path != null && mounted) setState(() => _coverPath = path);
  }

  Future<void> _save() async {
    final old = _old;
    final now = DateTime.now();
    final title = _title.text.trim();
    if (title.isEmpty) return _say('Title is required.');

    final alreadyOut = old != null &&
        old.isPublished &&
        old.publishedAt != null &&
        !old.publishedAt!.isAfter(now);
    DateTime? publishAt;
    switch (_publish) {
      case _Publish.draft:
        publishAt = null;
      case _Publish.schedule:
        publishAt = _scheduledAt;
        if (publishAt == null) return _say('Choose when to publish.');
        if (!publishAt.isAfter(now)) {
          return _say('The publish time must be in the future.');
        }
      case _Publish.now:
        publishAt = alreadyOut ? old.publishedAt : now;
    }
    final expiresAt = _expiresAt;
    if (expiresAt != null && !expiresAt.isAfter(publishAt ?? now)) {
      return _say('The expiry time must be after the publish time.');
    }

    if (_publish == _Publish.now && _notify && old?.notifiedAt == null) {
      final ok = await confirmAction(
        context,
        title: 'Publish and notify?',
        message: 'This sends a notification to '
            '${audiences[_audience]!.toLowerCase()}. It can\'t be undone.',
        button: 'Publish & notify',
      );
      if (!ok || !mounted) return;
    }

    final body = _body.text.trim();
    final fields = {
      'title': title,
      'summary': _summary.text.trim(),
      // Unchanged text keeps the formatting it was written with.
      if (old == null || body != old.text) 'content': textToHtml(body),
      'category': _category,
      'audience': _audience,
      'priority': _priority,
      'is_pinned': '$_pinned',
      'is_published': '${_publish != _Publish.draft}',
      'notify_on_publish': '$_notify',
      'published_at': publishAt?.toUtc().toIso8601String() ?? '',
      'expires_at': expiresAt?.toUtc().toIso8601String() ?? '',
    };

    setState(() => _saving = true);
    try {
      await widget.content
          .saveAnnouncement(id: old?.id, fields: fields, coverPath: _coverPath);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _say(errorText(e));
    }
  }

  Widget _choice(String label, String value, Map<String, String> options,
          ValueChanged<String> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: value,
          dropdownColor: AppTheme.surface,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final option in options.entries)
              DropdownMenuItem(value: option.key, child: Text(option.value)),
          ],
          onChanged: (picked) {
            if (picked != null) setState(() => onChanged(picked));
          },
        ),
      );

  String _when(DateTime time) => DateFormat('MMM d, y · h:mm a').format(time);

  @override
  Widget build(BuildContext context) {
    final old = _old;
    final formatted = old != null && old.content.contains('<');
    final button = switch (_publish) {
      _Publish.draft => 'Save draft',
      _Publish.schedule => 'Schedule',
      _Publish.now => old == null ? 'Publish' : 'Save changes',
    };
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
          title:
              Text(old == null ? 'New announcement' : 'Edit announcement')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: _title,
            maxLength: 220,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          TextField(
            controller: _summary,
            maxLength: 360,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Short summary'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            minLines: 5,
            maxLines: 14,
            decoration: InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
              helperText: formatted
                  ? 'Changing this text removes its formatting.'
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _pickCover,
            icon: const Icon(Icons.image_outlined),
            label: Text(_coverPath != null
                ? 'Cover: ${_coverPath!.split(RegExp(r'[/\\]')).last}'
                : old?.coverImage != null
                    ? 'Replace cover image'
                    : 'Add cover image'),
          ),
          const SizedBox(height: 16),
          _choice('Category', _category, announcementCategories,
              (v) => _category = v),
          _choice('Audience', _audience, audiences, (v) => _audience = v),
          _choice('Priority', _priority, priorities, (v) => _priority = v),
          const SectionTitle('Publishing'),
          Wrap(
            spacing: 8,
            children: [
              for (final option in const {
                _Publish.now: 'Publish now',
                _Publish.schedule: 'Schedule',
                _Publish.draft: 'Draft',
              }.entries)
                ChoiceChip(
                  label: Text(option.value),
                  selected: _publish == option.key,
                  selectedColor: AppTheme.primary,
                  labelStyle: const TextStyle(color: Colors.white),
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _publish = option.key),
                ),
            ],
          ),
          if (_publish == _Publish.schedule)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(_scheduledAt == null
                  ? 'Choose publish time'
                  : 'Publishes ${_when(_scheduledAt!)}'),
              onTap: () async {
                final picked = await _pickDateTime(_scheduledAt);
                if (picked != null && mounted) {
                  setState(() => _scheduledAt = picked);
                }
              },
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_busy),
            title: Text(_expiresAt == null
                ? 'Never expires'
                : 'Expires ${_when(_expiresAt!)}'),
            trailing: _expiresAt == null
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Remove expiry',
                    onPressed: () => setState(() => _expiresAt = null),
                  ),
            onTap: () async {
              final picked = await _pickDateTime(_expiresAt);
              if (picked != null && mounted) {
                setState(() => _expiresAt = picked);
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pin to the top'),
            subtitle: const Text('Up to 3 can be pinned'),
            value: _pinned,
            onChanged: (v) => setState(() => _pinned = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Notify members'),
            subtitle: Text(old?.notifiedAt != null
                ? 'Already sent'
                : 'Sends a notification when it goes live'),
            value: _notify,
            onChanged: old?.notifiedAt != null
                ? null
                : (v) => setState(() => _notify = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving...' : button),
          ),
        ],
      ),
    );
  }
}
