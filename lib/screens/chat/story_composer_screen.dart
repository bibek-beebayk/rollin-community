import 'dart:io';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../services/social_api.dart';
import '../social/social_widgets.dart';

/// Previews a picture and adds a caption. Pops with true once posted.
class StoryComposerScreen extends StatefulWidget {
  final ApiClient api;
  final String imagePath;

  const StoryComposerScreen(
      {super.key, required this.api, required this.imagePath});

  @override
  State<StoryComposerScreen> createState() => _StoryComposerScreenState();
}

class _StoryComposerScreenState extends State<StoryComposerScreen> {
  final _caption = TextEditingController();
  bool _posting = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    setState(() => _posting = true);
    final posted = await tryAction(
        context,
        () => SocialApi(widget.api)
            .postStory(widget.imagePath, _caption.text.trim()));
    if (!mounted) return;
    if (posted) {
      Navigator.pop(context, true);
    } else {
      setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black, title: const Text('New story')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Image.file(
                  File(widget.imagePath),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Center(
                      child: Icon(Icons.broken_image_outlined,
                          color: Colors.white38)),
                ),
              ),
              TextField(
                controller: _caption,
                maxLength: 280,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    const InputDecoration(hintText: 'Add a caption (optional)'),
              ),
              const Text('Your connections can see it for 24 hours.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.white60)),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _posting ? null : _post,
                child: Text(_posting ? 'Sharing...' : 'Share story'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
