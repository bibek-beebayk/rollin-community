import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// The API sends some media paths relative to the server.
String? mediaUrl(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  return Uri.parse(ApiClient.baseUrl).resolve(value).toString();
}

/// A profile picture, or the first letter of the name.
class UserAvatar extends StatelessWidget {
  final String name;
  final String? image;
  final double radius;

  const UserAvatar(
      {super.key, required this.name, this.image, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final url = mediaUrl(image);
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.primary,
      foregroundImage: url != null ? NetworkImage(url) : null,
      onForegroundImageError: url != null ? (_, __) {} : null,
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(
            fontSize: radius * 0.8,
            fontWeight: FontWeight.bold,
            color: Colors.white),
      ),
    );
  }
}
