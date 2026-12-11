import 'package:flutter/material.dart';

/// Asks before doing something. Returns true to go ahead.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String button,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: danger
              ? FilledButton.styleFrom(backgroundColor: Colors.redAccent)
              : null,
          child: Text(button),
        ),
      ],
    ),
  );
  return result == true;
}

/// Asks for a reason that has to be filled in. Returns null if cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String message,
  required String button,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) =>
          _ReasonDialog(title: title, message: message, button: button),
    );

class _ReasonDialog extends StatefulWidget {
  final String title;
  final String message;
  final String button;

  const _ReasonDialog(
      {required this.title, required this.message, required this.button});

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        scrollable: true,
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.message),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLines: 3,
              maxLength: 255,
              onChanged: (_) => setState(() {}),
              decoration:
                  const InputDecoration(labelText: 'Reason (required)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _reason.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, _reason.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: Text(widget.button),
          ),
        ],
      );
}
