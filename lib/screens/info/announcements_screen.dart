import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/info.dart';
import '../../services/info_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import 'announcement_screen.dart';

const _categories = {
  'all': 'All',
  'event': 'Events',
  'reward': 'Rewards',
  'maintenance': 'Maintenance',
  'vip': 'VIP',
};

/// Official updates. Pinned ones come first from the server.
class AnnouncementsScreen extends StatefulWidget {
  final ApiClient api;

  const AnnouncementsScreen({super.key, required this.api});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  String _category = 'all';

  Future<void> _open(Announcement item) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AnnouncementScreen(api: widget.api, id: item.id)));
    if (mounted) setState(() => item.isRead = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Announcements')),
      body: AsyncView<List<Announcement>>(
        load: InfoApi(widget.api).announcements,
        builder: (context, all, _) {
          final shown = all
              .where((a) => _category == 'all' || a.category == _category)
              .toList();
          return [
            Wrap(
              spacing: 8,
              children: [
                for (final entry in _categories.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _category == entry.key,
                    onSelected: (_) => setState(() => _category = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No announcements yet.',
                    textAlign: TextAlign.center),
              ),
            for (final item in shown) _card(item),
          ];
        },
      ),
    );
  }

  Widget _card(Announcement item) {
    final published = item.publishedAt;
    final details = [
      if (item.isPinned) 'Pinned',
      if (item.categoryLabel.isNotEmpty) item.categoryLabel,
      if (published != null) formatRelativeTime(published, DateTime.now()),
    ].join(' · ');
    return Panel(
      borderColor: item.isPinned ? AppTheme.accent : null,
      onTap: () => _open(item),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight:
                            item.isRead ? FontWeight.w500 : FontWeight.bold)),
                const SizedBox(height: 4),
                Text(details,
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary)),
                if (item.summary.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(item.summary,
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
          if (!item.isRead)
            const Padding(
              padding: EdgeInsets.only(left: 8, top: 4),
              child: Icon(Icons.circle,
                  size: 10, color: AppTheme.accent, semanticLabel: 'Unread'),
            ),
        ],
      ),
    );
  }
}
