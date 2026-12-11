import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/chat.dart';
import '../../theme/app_theme.dart';
import '../../widgets/user_avatar.dart';
import 'story_composer_screen.dart';
import 'story_viewer_screen.dart';

/// Your story, followed by your connections'.
class StoriesRow extends StatelessWidget {
  final ApiClient api;
  final String username;
  final String? picture;
  final List<StoryGroup> groups;

  /// Called after stories were added, watched or deleted.
  final VoidCallback onChanged;

  const StoriesRow({
    super.key,
    required this.api,
    required this.username,
    required this.groups,
    required this.onChanged,
    this.picture,
  });

  Future<void> _add(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = picked?.files.single.path;
    if (path == null || !context.mounted) return;
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => StoryComposerScreen(api: api, imagePath: path)));
    if (posted == true) onChanged();
  }

  Future<void> _watch(BuildContext context, StoryGroup group) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
            api: api, groups: groups, startGroup: groups.indexOf(group))));
    onChanged();
  }

  Widget _tile({
    required String label,
    required String name,
    required String? image,
    required Color ring,
    required VoidCallback onTap,
    VoidCallback? onAdd,
  }) =>
      Padding(
        padding: const EdgeInsets.only(right: 12),
        child: SizedBox(
          width: 68,
          child: Column(
            children: [
              Stack(
                children: [
                  GestureDetector(
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: ring, width: 2)),
                      child:
                          UserAvatar(name: name, image: image, radius: 26),
                    ),
                  ),
                  if (onAdd != null)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Tooltip(
                        message: 'Add story',
                        child: GestureDetector(
                          onTap: onAdd,
                          child: const CircleAvatar(
                            radius: 11,
                            backgroundColor: AppTheme.accent,
                            child:
                                Icon(Icons.add, size: 16, color: Colors.black),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final mine = groups.where((group) => group.isOwn).firstOrNull;
    const seen = Colors.white24;
    return SizedBox(
      height: 90,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _tile(
            label: mine == null ? 'Add story' : 'Your story',
            name: username,
            image: picture,
            ring: seen,
            onTap: () =>
                mine == null ? _add(context) : _watch(context, mine),
            onAdd: () => _add(context),
          ),
          for (final group in groups)
            if (!group.isOwn)
              _tile(
                label: group.author.username,
                name: group.author.username,
                image: group.author.picture,
                ring: group.hasUnviewed ? AppTheme.accent : seen,
                onTap: () => _watch(context, group),
              ),
        ],
      ),
    );
  }
}
