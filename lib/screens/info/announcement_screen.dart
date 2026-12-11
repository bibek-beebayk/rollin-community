import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/info.dart';
import '../../services/info_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';
import '../../widgets/user_avatar.dart';

/// One announcement. Opening it marks it as read.
class AnnouncementScreen extends StatelessWidget {
  final ApiClient api;
  final int id;

  const AnnouncementScreen({super.key, required this.api, required this.id});

  Future<Announcement> _load() async {
    final info = InfoApi(api);
    final item = await info.announcement(id);
    if (!item.isRead) {
      // A failed read receipt shouldn't hide the announcement.
      info.markAnnouncementRead(id).catchError((Object e) {
        debugPrint('Could not mark announcement read: $e');
      });
    }
    return item;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Announcement')),
      body: AsyncView<Announcement>(
        load: _load,
        builder: (context, item, _) {
          final cover = mediaUrl(item.coverImage);
          final published = item.publishedAt;
          return [
            if (cover != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              ),
            Text(item.title,
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(
              [
                if (item.categoryLabel.isNotEmpty) item.categoryLabel,
                if (published != null)
                  formatRelativeTime(published, DateTime.now()),
              ].join(' · '),
              style: const TextStyle(
                  fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            SelectableText(item.body.isEmpty ? item.summary : item.body,
                style: const TextStyle(height: 1.5)),
          ];
        },
      ),
    );
  }
}
