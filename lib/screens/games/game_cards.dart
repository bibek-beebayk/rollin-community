import 'package:flutter/material.dart';
import '../../models/games.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/user_avatar.dart';
import 'favorites.dart';

/// A game's artwork, or its emoji (or initials) when there is none.
class GameThumbnail extends StatelessWidget {
  final String? url;
  final String fallback;
  final double? width;
  final double height;

  const GameThumbnail(
      {super.key,
      required this.url,
      required this.fallback,
      this.width,
      required this.height});

  @override
  Widget build(BuildContext context) {
    final resolved = mediaUrl(url);
    final placeholder = Container(
      width: width,
      height: height,
      color: AppTheme.primary.withValues(alpha: 0.4),
      alignment: Alignment.center,
      child: Text(fallback, style: TextStyle(fontSize: height * 0.4)),
    );
    if (resolved == null) return placeholder;
    return Image.network(
      resolved,
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }
}

class FavoriteButton extends StatelessWidget {
  final String slug;

  const FavoriteButton(this.slug, {super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(
        valueListenable: FavoriteGames.slugs,
        builder: (context, favorites, _) {
          final favorite = favorites.contains(slug);
          return IconButton(
            tooltip: favorite ? 'Remove from favorites' : 'Add to favorites',
            icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
                color: favorite ? Colors.pinkAccent : null),
            onPressed: () => FavoriteGames.toggle(slug),
          );
        },
      );
}

/// `sam · 12.50x · 3m ago`
String describeWin(RecentWin win) => [
      win.username,
      formatMultiplier(win.multiplier),
      if (win.createdAt != null)
        formatRelativeTime(win.createdAt!, DateTime.now()),
    ].join(' · ');
