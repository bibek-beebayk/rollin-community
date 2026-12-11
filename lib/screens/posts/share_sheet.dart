import 'package:flutter/material.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/user_avatar.dart';
import '../social/social_widgets.dart';

/// Lets the player pick chats to send a post to.
Future<void> showShareSheet(
    BuildContext context, SocialApi social, int postId) async {
  final sent = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    builder: (_) => FractionallySizedBox(
        heightFactor: 0.7, child: _ShareSheet(social, postId)),
  );
  if (sent != null && context.mounted) {
    showMessage(context, 'Shared to $sent ${sent == 1 ? 'chat' : 'chats'}.');
  }
}

class _ShareSheet extends StatefulWidget {
  final SocialApi social;
  final int postId;

  const _ShareSheet(this.social, this.postId);

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  List<ShareTarget>? _targets;
  final Set<int> _selected = {};
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final targets = await widget.social.shareTargets();
      if (mounted) setState(() => _targets = targets);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final count =
          await widget.social.share(widget.postId, _selected.toList());
      if (mounted) Navigator.pop(context, count);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final targets = _targets;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Share to chats'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.redAccent)),
              ),
            Expanded(
              child: targets == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator()
                          : TextButton(
                              onPressed: _load, child: const Text('Retry')))
                  : targets.isEmpty
                      ? const Center(
                          child: Text(
                              'No chats yet. Message someone or join a group first.',
                              textAlign: TextAlign.center))
                      : ListView(
                          children: [
                            for (final target in targets)
                              CheckboxListTile(
                                value: _selected.contains(target.roomId),
                                onChanged: (checked) => setState(() {
                                  checked == true
                                      ? _selected.add(target.roomId)
                                      : _selected.remove(target.roomId);
                                }),
                                secondary: UserAvatar(
                                    name: target.name, image: target.picture),
                                title: Text(target.name),
                                subtitle: Text(target.subtitle),
                              ),
                          ],
                        ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _selected.isEmpty || _sending ? null : _send,
              child:
                  Text(_sending ? 'Sending...' : 'Send (${_selected.length})'),
            ),
          ],
        ),
      ),
    );
  }
}
