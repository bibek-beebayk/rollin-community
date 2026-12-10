import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/home.dart';
import 'package:staff_chat/models/user.dart';
import 'package:staff_chat/screens/home/player_home_screen.dart';
import 'package:staff_chat/screens/main_screen.dart';
import 'package:staff_chat/screens/profile_screen.dart';

/// Returns canned responses; never touches the network.
class FakeApi extends ApiClient {
  final Map<String, dynamic> responses;

  FakeApi(this.responses);

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    if (!responses.containsKey(endpoint)) {
      throw Exception('unexpected $endpoint');
    }
    return {'status': 'success', 'data': responses[endpoint]};
  }
}

Map<String, dynamic> responses() => {
      '/api/auth/intro-video/': {
        'revision': 2,
        'title': 'Welcome to Rollin',
        'duration_seconds': 45,
        'portrait': {'video': 'https://x.test/v.mp4'},
      },
      '/api/xp/status/': {
        'total_xp': 450,
        'rank': 'silver',
        'rank_label': 'Silver',
        'next_rank': 'gold',
        'next_rank_xp': 1000,
        'xp_to_next_rank': 550,
        'rank_progress_percent': 45,
        'global_rank': 12,
      },
      '/api/rewards/streak/': {
        'current_streak': 3,
        'target_days': 7,
        'days_remaining': 4,
        'reward_amount': '5.00',
      },
      '/api/points/balance/': {'balance': '1250.00'},
      '/api/xp/daily-progress/': [
        {'slug': 'a', 'label': 'Play a round', 'target_count': 1}
      ],
      '/api/xp/achievements/': [
        {'slug': 'first', 'label': 'First win', 'unlocked': true},
        {'slug': 'ten', 'label': 'Ten wins', 'unlocked': false},
      ],
      '/api/plinko/history/': [
        {'mode': 'free_drop', 'created_at': '2026-03-04T10:00:00Z'}
      ],
      '/api/slots/history/': [],
      '/api/events/active/': [],
      '/api/social/connections/': [
        {
          'status': 'accepted',
          'requester': {'id': 1, 'username': 'me'},
          'receiver': {
            'id': 2,
            'username': 'buddy',
            'presence_status': 'ONLINE'
          },
        }
      ],
      '/api/analytics/recent-activity/?limit=2': [
        {
          'actor': {'username': 'sam'},
          'action': 'won big'
        }
      ],
      '/api/posts/': [
        {'id': 5, 'title': 'Big news', 'content': '<p>Hello</p>'}
      ],
      '/api/games/stats/?range=all': {
        'rounds_played': 10,
        'total_wins': 4,
        'highest_multiplier': '12.50',
        'games': {
          'slots': {'rounds_played': 10, 'total_wins': 4}
        },
      },
      '/api/games/stats/?range=week': {'rounds_played': 0, 'total_wins': 0},
    };

User player({bool hasPassword = true}) => User.fromJson({
      'id': 1,
      'username': 'me',
      'email': 'me@x.test',
      'user_type': 'player',
      'is_verified': true,
      'has_usable_password': hasPassword,
    });

/// A tall phone, so everything on the page can be tapped.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(500, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('recent games keep the latest play of each, newest first', () {
    final games = recentGames([
      {'mode': 'classic', 'created_at': '2026-03-01T00:00:00Z'},
      {'mode': 'classic', 'created_at': '2026-03-03T00:00:00Z'},
    ], [
      {'created_at': '2026-03-02T00:00:00Z'}
    ]);
    expect(games.map((g) => g.label), ['Plinko', 'Rollin 3x3']);
    expect(games.first.playedAt.day, 3);
  });

  testWidgets('player home shows every section', (tester) async {
    usePhoneScreen(tester);
    MainTab? opened;
    await tester.pumpWidget(MaterialApp(
      home: PlayerHomeView(
        user: player(),
        api: FakeApi(responses()),
        onOpenTab: (tab) => opened = tab,
      ),
    ));
    await tester.pumpAndSettle();

    for (final text in [
      'Welcome back, me. Ready to roll?',
      'Welcome to Rollin',
      'Silver',
      'Login streak',
      '⭐ 1,250 RP',
      'Play a round',
      'Plinko: Free Drop',
      'None scheduled yet',
      '1 online',
      'sam won big',
      'Big news',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Set up your password'), findsNothing);

    await tester.tap(find.text('All games'));
    expect(opened, MainTab.games);

    await tester.tap(find.text('Skip for now'));
    await tester.pumpAndSettle();
    expect(find.text('Rollin intro · 0:45'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one failed section leaves the rest of home working',
      (tester) async {
    usePhoneScreen(tester);
    final data = responses()..remove('/api/points/balance/');
    await tester.pumpWidget(MaterialApp(
      home: PlayerHomeView(
        user: player(hasPassword: false),
        api: FakeApi(data),
        onOpenTab: (_) {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load your Reward Points.'), findsOneWidget);
    expect(find.text('Silver'), findsOneWidget);
    expect(find.text('Set up your password'), findsOneWidget);
  });

  testWidgets('profile shows rank, achievements and stats', (tester) async {
    usePhoneScreen(tester);
    String? saved;
    await tester.pumpWidget(MaterialApp(
      home: ProfileView(
        user: player(),
        api: FakeApi(responses()),
        onSaveUsername: (name) async => saved = name,
        onSavePhoto: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('SILVER'), findsOneWidget);
    expect(find.text('#12'), findsOneWidget);
    expect(find.text('1 of 2 unlocked'), findsOneWidget);
    expect(find.text('12.50x'), findsOneWidget);
    expect(find.text('4 / 10 wins · 40%'), findsOneWidget);

    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.text('No rounds this week'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit username'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'new_name');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, 'new_name');
    expect(tester.takeException(), isNull);
  });
}
