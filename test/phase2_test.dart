import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/points.dart';
import 'package:staff_chat/screens/rewards/challenges_screen.dart';
import 'package:staff_chat/screens/rewards/leaderboards_screen.dart';
import 'package:staff_chat/screens/rewards/levels_screen.dart';
import 'package:staff_chat/screens/rewards/redeem_points_sheet.dart';
import 'package:staff_chat/screens/rewards/redeem_reward_screen.dart';
import 'package:staff_chat/screens/rewards/rewards_screen.dart';
import 'package:staff_chat/services/reward_link_service.dart';
import 'package:staff_chat/utils/points_activity.dart';
import 'package:staff_chat/widgets/celebrations.dart';

/// Returns canned responses and records writes; never touches the network.
class FakeApi extends ApiClient {
  final Map<String, dynamic> responses;
  final List<String> calls = [];

  FakeApi(this.responses);

  dynamic _reply(String endpoint) {
    if (!responses.containsKey(endpoint)) {
      throw Exception('unexpected $endpoint');
    }
    return {'status': 'success', 'data': responses[endpoint]};
  }

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async =>
      _reply(endpoint);

  @override
  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    calls.add('POST $endpoint $body');
    return _reply(endpoint);
  }
}

final streakJson = {
  'current_streak': 3,
  'target_days': 7,
  'days_remaining': 4,
  'reward_amount': '5.00',
  'reward_available': false,
};

PointsLedgerEntry round(int id, String game, {double delta = 1}) =>
    PointsLedgerEntry.fromJson({
      'id': id,
      'entry_type': 'game_round',
      'delta': '$delta',
      'metadata': {'game': game},
      'created_at': '2026-03-04T10:00:00Z',
    });

/// A tall phone, so lazy lists build everything under test.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('three or more rounds of one game collapse into one row', () {
    final rows = groupRounds([
      round(1, 'slots'),
      round(2, 'slots', delta: -3),
      round(3, 'slots'),
      round(4, 'plinko'),
      round(5, 'plinko'),
    ]);
    expect(rows.map((r) => r.entries.length), [3, 1, 1]);
    expect(rows.first.delta, -1);
    expect(entryLabel(rows.first.first), 'Rollin 3x3');
  });

  test('redemption amounts are validated', () {
    String? check(String text) =>
        validateRedeemAmount(text, minimum: 100, balance: 250.5);
    expect(check(''), isNotNull);
    expect(check('99'), isNotNull);
    expect(check('251'), isNotNull);
    expect(check('250'), isNull);
  });

  test('only complete reward links on our site are accepted', () {
    const query = 'amount=5.00&reward_id=abc&expires=1900000000&signature=sig';
    RewardLink? parse(String url) => RewardLink.parse(Uri.parse(url));

    final win = parse('https://community.hrlzone.com/redeem?source=win&$query');
    expect(win?.source, 'win');
    expect(win?.rewardId, 'abc');
    final scratch =
        parse('https://community.hrlzone.com/scratch-redeem?$query');
    expect(scratch?.source, 'scratch');
    expect(scratch?.query['source'], 'scratch');

    expect(parse('https://evil.test/redeem?source=win&$query'), isNull);
    expect(parse('https://community.hrlzone.com/chat?source=win&$query'),
        isNull);
    expect(parse('https://community.hrlzone.com/redeem?source=win&amount=5'),
        isNull);
  });

  testWidgets('rewards shows balance, streak and history', (tester) async {
    usePhoneScreen(tester);
    final api = FakeApi({
      '/api/points/balance/': {'balance': '1250.00', 'lifetime_earned': 3000},
      '/api/points/info/': {
        'min_redemption_points': 1000,
        'rp_to_credit_rate': '0.001',
        'earn_actions': [
          {'slug': 'post', 'label': 'Write a post', 'points_value': 5}
        ],
      },
      '/api/rewards/streak/': streakJson,
      '/api/points/ledger/?limit=10&offset=0': {
        'results': [
          {'id': 1, 'entry_type': 'admin_adjustment', 'delta': '25.00'}
        ],
        'meta': {'has_more': false},
      },
    });
    await tester.pumpWidget(MaterialApp(home: RewardsScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('⭐ 1,250'), findsOneWidget);
    expect(find.text('✓ Ready to redeem'), findsOneWidget);
    expect(find.text('Login streak'), findsOneWidget);
    expect(find.text('Write a post'), findsOneWidget);
    expect(find.text('Admin Adjustment'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Redeem'));
    await tester.pumpAndSettle();
    expect(find.text('Redeem Reward Points'), findsOneWidget);
    expect(api.calls, isEmpty, reason: 'nothing is sent until submitted');
    expect(tester.takeException(), isNull);
  });

  testWidgets('challenges open on the first period with items',
      (tester) async {
    usePhoneScreen(tester);
    final api = FakeApi({
      '/api/xp/daily-progress/': [
        {
          'slug': 'w',
          'label': 'Play ten rounds',
          'challenge_period': 'weekly',
          'target_count': 10,
          'current_count': 4,
          'xp_value': 50,
        }
      ],
      '/api/xp/status/': {'rank_label': 'Silver', 'next_rank': 'gold'},
    });
    await tester.pumpWidget(MaterialApp(home: ChallengesScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Weekly (1)'), findsOneWidget);
    expect(find.text('4 / 10'), findsNWidgets(2)); // next up and the tab
    expect(tester.takeException(), isNull);
  });

  testWidgets('levels list opens a tier', (tester) async {
    usePhoneScreen(tester);
    final api = FakeApi({
      '/api/xp/rank-tiers/': {
        'caller': {'total_xp': 120},
        'tiers': [
          {
            'slug': 'bronze',
            'label': 'Bronze',
            'min_xp': 0,
            'max_xp': 499,
            'is_current': true,
            'is_unlocked': true,
            'sub_ranges': [
              {'sub_level_label': 'I', 'min_xp': 0, 'max_xp': 249}
            ],
          },
          {'slug': 'silver', 'label': 'Silver', 'min_xp': 500},
        ],
      },
    });
    await tester.pumpWidget(MaterialApp(home: LevelsScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bronze'));
    await tester.pumpAndSettle();

    expect(find.text('Current level: Bronze I'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaderboard shows podium, own position and filters',
      (tester) async {
    usePhoneScreen(tester);
    Map<String, dynamic> entry(int rank) => {
          'rank': rank,
          'user_id': rank,
          'username': 'player$rank',
          'tier_slug': 'gold',
          'tier_label': 'Gold',
          'score': 1000 - rank,
        };
    final api = FakeApi({
      leaderboardPath(Board.xp, 'all', null): {
        'entries': [for (var i = 1; i <= 5; i++) entry(i)],
        'total': 5,
        'me': {'rank': 4, 'entry': entry(4), 'gap_to_next': 1},
      },
      leaderboardPath(Board.xp, 'week', null): {'entries': [], 'total': 0},
    });
    await tester.pumpWidget(MaterialApp(home: LeaderboardsScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Your position: #4 of 5'), findsOneWidget);
    expect(find.text('player4 (You)'), findsOneWidget);
    expect(find.text('player1'), findsOneWidget);

    // The test font is wide, so the chip may need scrolling into view.
    await tester.ensureVisible(find.text('This week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A fresh week'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('popups show once each, in order', (tester) async {
    usePhoneScreen(tester);
    final api = FakeApi({
      '/api/rewards/streak/visit/': streakJson,
      '/api/xp/status/': {
        'pending_level_up': {'rank': 'silver', 'rank_label': 'Silver'}
      },
      '/api/xp/daily-progress/': [
        {'slug': 'daily_login', 'completed': true, 'xp_value': 10}
      ],
      '/api/xp/acknowledge-level-up/': <String, dynamic>{},
    });
    await tester.pumpWidget(MaterialApp(
      home: CelebrationHost(userId: 1, api: api, child: const Scaffold()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Level Up!'), findsOneWidget);
    await tester.tap(find.text('Awesome!'));
    await tester.pumpAndSettle();
    expect(find.text('Daily Login Reward'), findsOneWidget);
    await tester.tap(find.text('Nice!'));
    await tester.pumpAndSettle();
    expect(find.text('7-Day Streak'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(api.calls.where((c) => c.contains('acknowledge')), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reward link is sent only after confirming', (tester) async {
    final api = FakeApi({'/api/rewards/scratch-redemptions/': {}});
    final link = RewardLink.parse(Uri.parse(
        'https://community.hrlzone.com/redeem?source=win&amount=5.00&reward_id=abc&expires=1900000000&signature=sig'))!;
    await tester.pumpWidget(MaterialApp(
      home: RedeemRewardScreen(link: link, api: api, initialUsername: ''),
    ));
    expect(find.text('\$5.00'), findsOneWidget);

    await tester.tap(find.text('Confirm Redemption'));
    await tester.pump();
    expect(api.calls, isEmpty);

    await tester.enterText(find.byType(TextField), 'lucky');
    await tester.tap(find.text('Confirm Redemption'));
    await tester.pumpAndSettle();
    expect(api.calls.single, contains('hi_rollin_username: lucky'));
    expect(find.text('Done'), findsOneWidget);
  });
}
