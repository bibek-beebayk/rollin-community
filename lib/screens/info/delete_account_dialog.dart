import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';

/// Asks the user to type DELETE, then removes the account and returns to login.
Future<void> confirmDeleteAccount(BuildContext context) async {
  final navigator = Navigator.of(context);
  final deleted = await showDialog<bool>(
    context: context,
    builder: (_) =>
        DeleteAccountDialog(onDelete: context.read<AuthProvider>().deleteAccount),
  );
  if (deleted == true) navigator.popUntil((route) => route.isFirst);
}

class DeleteAccountDialog extends StatefulWidget {
  final Future<void> Function() onDelete;

  const DeleteAccountDialog({super.key, required this.onDelete});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  String _typed = '';
  bool _deleting = false;
  String? _error;

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.onDelete();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      title: const Text('Delete account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('This permanently deletes your account and everything in '
              'it, including points, XP, posts and chats. It cannot be undone.'),
          const SizedBox(height: 16),
          TextField(
            enabled: !_deleting,
            autocorrect: false,
            onChanged: (value) => setState(() => _typed = value),
            decoration: const InputDecoration(hintText: 'Type DELETE'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _deleting || _typed.trim() != 'DELETE' ? null : _delete,
          style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
          child: Text(_deleting ? 'Deleting…' : 'Delete forever'),
        ),
      ],
    );
  }
}
