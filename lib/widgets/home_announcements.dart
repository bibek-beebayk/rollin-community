import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../models/info.dart';
import '../screens/info/announcement_screen.dart';
import '../screens/info/announcements_screen.dart';
import '../services/info_api.dart';
import 'panels.dart';
import 'section.dart';
import 'user_avatar.dart' show mediaUrl;

/// The latest live announcements (the server returns pinned ones first).
/// Takes up no space when there are none. Bump [generation] to reload.
class HomeAnnouncements extends StatefulWidget {
  final ApiClient api;
  final int generation;

  const HomeAnnouncements({super.key, required this.api, this.generation = 0});

  @override
  State<HomeAnnouncements> createState() => _HomeAnnouncementsState();
}

class _HomeAnnouncementsState extends State<HomeAnnouncements> {
  Future<void> _open(Widget page, VoidCallback reload) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Section<List<Announcement>>(
        name: 'announcements',
        generation: widget.generation,
        load: () async =>
            (await InfoApi(widget.api).announcements()).take(3).toList(),
        builder: (context, items, reload) {
          if (items.isEmpty) return const SizedBox.shrink();
          return Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Announcements',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      onPressed: () => _open(
                          AnnouncementsScreen(api: widget.api), reload),
                      child: const Text('View all'),
                    ),
                  ],
                ),
                for (final item in items) _row(item, reload),
              ],
            ),
          );
        },
      );

  Widget _row(Announcement item, VoidCallback reload) {
    final image = mediaUrl(item.coverImage);
    const fallback = ColoredBox(
      color: Color(0x336D28D9),
      child: Center(child: Icon(Icons.campaign_outlined)),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              _open(AnnouncementScreen(api: widget.api, id: item.id), reload),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 96,
                    height: 50,
                    child: image == null
                        ? fallback
                        : Image.network(
                            image,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => fallback,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: item.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w700)),
                      if (item.summary.isNotEmpty)
                        Text(item.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.65))),
                    ],
                  ),
                ),
                if (!item.isRead)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(Icons.circle,
                        size: 10,
                        color: Color(0xFFF5C542),
                        semanticLabel: 'Unread'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
