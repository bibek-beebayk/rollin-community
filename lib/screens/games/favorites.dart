import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Favourite games, kept on this device as the website does.
class FavoriteGames {
  static const _key = 'favorite_game_slugs';
  static final ValueNotifier<Set<String>> slugs = ValueNotifier(<String>{});

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    slugs.value = (prefs.getStringList(_key) ?? []).toSet();
  }

  static Future<void> toggle(String slug) async {
    final next = {...slugs.value};
    if (!next.remove(slug)) next.add(slug);
    slugs.value = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, next.toList());
  }
}
