import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import 'hilo_screen.dart';
import 'plinko_screen.dart';
import 'rocket_screen.dart';
import 'slots_screen.dart';

/// The playable screen for a game, or null if the app doesn't have it yet.
Widget? gameScreen(String slug, ApiClient api) => switch (slug) {
      'plinko' => PlinkoScreen(api: api),
      'slots' => SlotsScreen(api: api),
      'rocket' => RocketScreen(api: api),
      'hilo' => HiLoScreen(api: api),
      _ => null,
    };
