import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/user.dart';
import 'package:staff_chat/screens/onboarding_screen.dart';
import 'package:staff_chat/screens/username_setup_screen.dart';
import 'package:staff_chat/services/onboarding_service.dart';
import 'package:staff_chat/services/points_service.dart';
import 'package:staff_chat/services/streak_service.dart';
import 'package:staff_chat/services/xp_service.dart';
import 'package:staff_chat/utils/notification_link.dart';

/// Returns canned responses and records writes; never touches the network.
class FakeApi extends ApiClient {
  final Map<String, dynamic> responses;
  final List<String> calls = [];

  FakeApi(this.responses);

  dynamic _reply(String endpoint) => {
        'status': 'success',
        'data': responses[endpoint] ?? <String, dynamic>{},
      };

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async =>
      _reply(endpoint);

  @override
  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    calls.add('POST $endpoint $body');
    return _reply(endpoint);
  }

  @override
  Future<dynamic> patch(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    calls.add('PATCH $endpoint $body');
    return _reply(endpoint);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('notification room id', () {
    test('reads the data field and both link formats', () {
      expect(roomIdFromPushData({'room_id': '7'}), 7);
      expect(roomIdFromPushData({'link': 'https://x.test/chat?room_id=12'}), 12);
      expect(roomIdFromPushData({'link': '/chat?a=1&room_id=13'}), 13);
      expect(roomIdFromPushData({'link': 'https://x.test/chat/14'}), 14);
    });

    test('ignores links that are not chats', () {
      expect(roomIdFromPushData({'link': '/posts/5'}), isNull);
      expect(roomIdFromPushData({}), isNull);
    });
  });

  test('username rules match the website', () {
    expect(validateUsername('ab'), isNotNull);
    expect(validateUsername('has space'), isNotNull);
    expect(validateUsername('good.name_1@+-'), isNull);
  });

  test('user reads needs_username_setup', () {
    expect(User.fromJson({'id': 1, 'needs_username_setup': true})
        .needsUsernameSetup, isTrue);
    expect(User.fromJson({'id': 1}).needsUsernameSetup, isFalse);
  });

  test('data layer parses decimal strings and wrapped responses', () async {
    final api = FakeApi({
      '/api/points/balance/': {'balance': '125.50', 'lifetime_earned': 300},
      '/api/points/ledger/?limit=10&offset=0': {
        'results': [
          {'id': 1, 'delta': '-5.00', 'action': {'label': 'Redeemed'}}
        ],
        'meta': {'has_more': true, 'count': 11},
      },
      '/api/rewards/streak/': {
        'current_streak': 3,
        'target_days': 7,
        'reward_amount': '5.00',
        'active_redemption_request': null,
      },
      '/api/xp/status/': {
        'total_xp': 450,
        'rank': 'silver',
        'rank_progress_percent': 42.5,
        'pending_level_up': {'rank': 'silver', 'rank_label': 'Silver'},
      },
      '/api/xp/daily-progress/': [
        {'slug': 'daily_login', 'completed': true, 'xp_value': 10}
      ],
    });

    expect((await PointsService(api).getBalance()).balance, 125.5);
    final ledger = await PointsService(api).getLedger();
    expect(ledger.entries.single.delta, -5);
    expect(ledger.entries.single.actionLabel, 'Redeemed');
    expect(ledger.hasMore, isTrue);
    final streak = await StreakService(api).getStreak();
    expect(streak.currentStreak, 3);
    expect(streak.rewardAmount, 5);
    expect(streak.activeRedemption, isNull);
    final xp = await XpService(api).getStatus();
    expect(xp.totalXp, 450);
    expect(xp.pendingLevelUp?.rankLabel, 'Silver');
    expect((await XpService(api).getDailyProgress()).single.completed, isTrue);
  });

  testWidgets('onboarding: welcome, connect, finish, then the app',
      (tester) async {
    final api = FakeApi({
      '/api/social/onboarding/state/': {
        'has_completed_social_onboarding': false
      },
      '/api/social/suggestions/players/': [
        {'id': 9, 'username': 'lucky', 'headline': 'Verified player'}
      ],
    });
    await tester.pumpWidget(MaterialApp(
      home: OnboardingGate(
        service: OnboardingService(api),
        child: const Text('main app'),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Let's Go!"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.text('Requested'), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('main app'), findsOneWidget);
    expect(api.calls.any((c) => c.contains('connections/create')), isTrue);
    expect(api.calls.last, contains('has_completed_social_onboarding: true'));
  });

  testWidgets('onboarding is skipped once completed', (tester) async {
    final api = FakeApi({
      '/api/social/onboarding/state/': {'has_completed_social_onboarding': true}
    });
    await tester.pumpWidget(MaterialApp(
      home: OnboardingGate(
        service: OnboardingService(api),
        child: const Text('main app'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('main app'), findsOneWidget);
  });
}
