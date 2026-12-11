import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/user_avatar.dart';
import 'user_profile_screen.dart';

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));

/// Asks before doing something that can't be undone.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action)),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Runs a request, showing the server's message if it fails.
Future<bool> tryAction(
    BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e));
    return false;
  }
}

Future<void> openProfile(
        BuildContext context, ApiClient api, int myId, int userId) =>
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            UserProfileScreen(api: api, myId: myId, userId: userId)));

/// A name with a tick for verified members.
class PersonName extends StatelessWidget {
  final Person person;
  final TextStyle style;

  const PersonName(this.person,
      {super.key,
      this.style = const TextStyle(fontWeight: FontWeight.w600)});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(person.username,
                overflow: TextOverflow.ellipsis, style: style),
          ),
          if (person.isVerified) ...[
            const SizedBox(width: 4),
            const Icon(Icons.verified, size: 15, color: AppTheme.accent),
          ],
          if (person.isStaff) ...[
            const SizedBox(width: 6),
            const Text('Official',
                style: TextStyle(fontSize: 11, color: AppTheme.primaryLight)),
          ],
        ],
      );
}

class PersonRow extends StatelessWidget {
  final Person person;
  final String? subtitle;
  final VoidCallback onTap;
  final List<Widget> actions;

  const PersonRow({
    super.key,
    required this.person,
    required this.onTap,
    this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final line = subtitle ?? person.headline;
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          UserAvatar(name: person.username, image: person.picture),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonName(person),
                if (line.isNotEmpty)
                  Text(line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: AppTheme.textSecondary)),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}
