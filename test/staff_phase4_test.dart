import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/dashboard.dart';
import 'package:staff_chat/screens/staff/home_screen.dart';
import 'package:staff_chat/services/dashboard_api.dart';
import 'package:staff_chat/services/requests_api.dart';
import 'package:staff_chat/services/support_api.dart';

class FakeApi extends ApiClient {
  final List<String> gets = [];
  final List<(String, Object?)> patches = [];
  bool failStats = false;
  int waiting = 3;
  int pending = 1;

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    gets.add(endpoint);
    if (endpoint.contains('home-stats')) {
      if (failStats) throw Exception('stats are down');
      return {
        'active_members': 250,
        'new_members_7d_total': 12,
        'online_now': 7,
        'pending_points_redemptions': 0,
      };
    }
    if (endpoint.contains('summary')) return {'waiting_total': waiting};
    if (endpoint.contains('recent-activity')) {
      return {
        'status': 'success',
        'data': [
          for (var i = 0; i < 6; i++)
            {
              'kind': 'post',
              'actor': {'username': 'writer$i'},
              'action': 'published',
              'target_title': 'News',
              'created_at': '2026-01-01T00:00:00Z',
            }
        ],
      };
    }
    return {
      'results': [
        if (pending > 0)
          {
            'key': 'streak-1',
            'kind': 'streak',
            'id': 1,
            'source_label': 'Login Streak',
            'status': 'pending',
            'status_label': 'Pending',
            'amount': '5.00',
            'user': {'id': 41, 'username': 'player1'},
          }
      ],
      'counts': {'pending': pending, 'approved': 0},
    };
  }

  @override
  Future<dynamic> patch(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    patches.add((endpoint, body));
    return {};
  }
}

Future<void> open(WidgetTester tester, FakeApi api,
    {VoidCallback? onOpenChats, void Function(int)? onWaiting}) async {
  // Tall enough that the whole page is built.
  tester.view.physicalSize = const Size(1080, 5000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData.dark(),
    home: HomeScreen(
      dashboard: DashboardApi(api),
      requests: RequestsApi(api),
      support: SupportApi(api),
      onOpenChats: onOpenChats ?? () {},
      onWaiting: onWaiting,
      username: 'sam',
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('runs of new accounts collapse into one line', () {
    final now = DateTime(2026, 5, 5, 12);
    ActivityItem item(String kind, String actor) => ActivityItem(
        kind: kind, actor: actor, action: 'joined', createdAt: now);
    final rows = activityRows(
        [item('account', 'a'), item('account', 'b'), item('post', 'c')], now);
    expect([for (final r in rows) r.text],
        ['2 new members joined today', 'c joined']);
  });

  testWidgets('shows what needs action and the community numbers',
      (tester) async {
    var openedChats = false;
    int? waiting;
    await open(tester, FakeApi(),
        onOpenChats: () => openedChats = true,
        onWaiting: (n) => waiting = n);

    expect(find.text('chats waiting for a reply'), findsOneWidget);
    expect(waiting, 3);
    expect(find.text('250'), findsOneWidget);
    expect(find.text('+12'), findsOneWidget);
    expect(find.text('player1'), findsOneWidget);

    await tester.tap(find.text('Answer chats'));
    expect(openedChats, isTrue);
  });

  testWidgets('a card opens the matching request list', (tester) async {
    final api = FakeApi();
    await open(tester, api);
    await tester.tap(find.text('To pay'));
    await tester.pumpAndSettle();
    expect(api.gets.any((g) => g.contains('status=approved')), isTrue);
  });

  testWidgets('quick approve asks first', (tester) async {
    final api = FakeApi();
    await open(tester, api);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(api.patches, isEmpty);

    await tester.tap(find.text('Approve request'));
    await tester.pumpAndSettle();
    expect(api.patches.single.$1, '/api/rewards/streak/redemptions/1/');
    expect(api.patches.single.$2, {'status': 'approved', 'staff_note': ''});
  });

  testWidgets('activity filters and loads more', (tester) async {
    final api = FakeApi();
    await open(tester, api);
    expect(find.text('writer2 published News'), findsOneWidget);
    expect(find.text('writer3 published News'), findsNothing);

    await tester.tap(find.text('See more'));
    await tester.pumpAndSettle();
    expect(api.gets.last, contains('limit=20'));
    expect(find.text('writer5 published News'), findsOneWidget);

    await tester.tap(find.text('Rewards'));
    await tester.pumpAndSettle();
    expect(api.gets.last, contains('kind=reward'));
  });

  testWidgets('says all caught up when nothing waits', (tester) async {
    await open(
        tester,
        FakeApi()
          ..waiting = 0
          ..pending = 0);
    expect(find.text('All caught up'), findsOneWidget);
    expect(find.text('All chats answered'), findsOneWidget);
  });

  testWidgets('one failing part leaves the rest visible', (tester) async {
    await open(tester, FakeApi()..failStats = true);
    expect(find.textContaining('stats are down'), findsOneWidget);
    expect(find.text('player1'), findsOneWidget);
    expect(find.text('Community'), findsNothing);
  });
}
