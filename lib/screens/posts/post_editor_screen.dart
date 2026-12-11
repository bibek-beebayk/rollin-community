import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/user_avatar.dart';
import '../social/social_widgets.dart';

/// Writes a new post, or edits [post]. Pops with true once saved.
class PostEditorScreen extends StatefulWidget {
  final ApiClient api;
  final FeedPost? post;

  const PostEditorScreen({super.key, required this.api, this.post});

  @override
  State<PostEditorScreen> createState() => _PostEditorScreenState();
}

class _PostEditorScreenState extends State<PostEditorScreen> {
  late final _title = TextEditingController(text: widget.post?.title ?? '');
  late final _content = TextEditingController(text: widget.post?.text ?? '');
  late String _visibility = switch (widget.post?.visibility) {
    'private' => 'private',
    'connections' => 'connections',
    _ => 'public',
  };
  final List<String> _newImages = [];
  final Set<int> _removed = {};
  bool _saving = false;

  List<PostImage> get _existing => widget.post?.images ?? const [];

  int get _imageCount =>
      _existing.where((image) => !_removed.contains(image.id)).length +
      _newImages.length;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final picked = await FilePicker.platform
        .pickFiles(type: FileType.image, allowMultiple: true);
    if (picked == null || !mounted) return;
    final paths = picked.paths.whereType<String>().toList();
    final room = maxPostImages - _imageCount;
    setState(() => _newImages.addAll(paths.take(room)));
    if (paths.length > room) {
      showMessage(context, 'You can add up to $maxPostImages images.');
    }
  }

  Future<void> _save() async {
    final text = _content.text.trim();
    if (text.isEmpty) {
      showMessage(context, 'Write something first.');
      return;
    }
    setState(() => _saving = true);
    final post = widget.post;
    final saved = await tryAction(
      context,
      () => SocialApi(widget.api).savePost(
        id: post?.id,
        title: _title.text.trim(),
        // Unchanged text keeps its original formatting.
        content: post != null && text == post.text ? post.content : text,
        visibility: _visibility,
        imagePaths: _newImages,
        removeImageIds: _removed,
      ),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
    }
  }

  Widget _thumbnail(ImageProvider image,
          {required bool removed, VoidCallback? onToggle}) =>
      Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Opacity(
              opacity: removed ? 0.3 : 1,
              child: Image(
                  image: image, width: 90, height: 90, fit: BoxFit.cover),
            ),
          ),
          if (onToggle != null)
            Positioned(
              right: 2,
              top: 2,
              child: InkWell(
                onTap: onToggle,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.black87,
                  child: Icon(removed ? Icons.undo : Icons.close,
                      size: 15, color: Colors.white),
                ),
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
          title: Text(widget.post == null ? 'New post' : 'Edit post')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Title (optional)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _content,
            minLines: 5,
            maxLines: 12,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                hintText: 'What do you want to share?'),
          ),
          const SectionTitle('Who can see it'),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'public', label: Text('Public')),
              ButtonSegment(value: 'connections', label: Text('Connections')),
              ButtonSegment(value: 'private', label: Text('Private')),
            ],
            selected: {_visibility},
            onSelectionChanged: (choice) =>
                setState(() => _visibility = choice.first),
          ),
          const SizedBox(height: 8),
          SectionTitle('Photos ($_imageCount/$maxPostImages)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final image in _existing)
                _thumbnail(
                  NetworkImage(mediaUrl(image.url)!),
                  removed: _removed.contains(image.id),
                  onToggle: image.id == null
                      ? null
                      : () {
                          final id = image.id!;
                          if (_removed.contains(id) &&
                              _imageCount >= maxPostImages) {
                            return;
                          }
                          setState(() => _removed.contains(id)
                              ? _removed.remove(id)
                              : _removed.add(id));
                        },
                ),
              for (final path in _newImages)
                _thumbnail(
                  FileImage(File(path)),
                  removed: false,
                  onToggle: () => setState(() => _newImages.remove(path)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Add photos'),
            onPressed: _imageCount >= maxPostImages ? null : _pickImages,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving
                ? 'Saving...'
                : widget.post == null
                    ? 'Publish'
                    : 'Save changes'),
          ),
        ],
      ),
    );
  }
}
