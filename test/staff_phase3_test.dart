import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/screens/staff/requests_screen.dart';
import 'package:staff_chat/services/requests_api.dart';
import 'package:staff_chat/services/support_api.dart';

Map<String, dynamic> request(int id,
        {String kind = 'streak', String status = 'pending'}) =>
    {
      'key': '$kind-$id',
      'kind': kind,
      'id': id,
      'source': kind == 'points' ? 'points' : 'login_streak',
      'source_label': kind == 'points' ? 'Points' : 'Login Streak',
      'status': status,
      'status_label': status,
      'amount': '5.00',
      'unit': 'usd',
      'user': {'id': 40 + id, 'username': 'player$id', 'email': 'p@x.test'},
      'hi_rollin_username': kind == 'points' ? '' : 'hr$id',
      'created_at': '2026-01-01T00:00:00Z',
      'verification_summary': {'target_days': 7, 'is_consecutive': false},
      'detail': {
        'verification_entries': [
          {'id': 1, 'login_date': '2026-01-01'}
        ],
      },
    };

class FakeApi extends ApiClient {
  final List<String> gets = [];
  final List<(String, Object?)> patches = [];
  List<Map<String, dynamic>> results = [
    request(1),
    request(2, kind: 'points', status: 'approved'),
  ];

  /// Thrown by the next review.
  String? failure;

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    gets.add(endpoint);
    return {
      'status': 'success',
      'data': {
        'results': results,
        'next_offset': null,
        'counts': {
          'pending': 1,
          'approved': 1,
          'amount_awaiting': '10.00',
          'by_source': {'login_streak': 1, 'points': 1},
        },
      },
    };
  }

  @override
  Future<dynamic> patch(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    patches.add((endpoint, body));
    if (failure != null) throw Exception(failure);
    return {};
  }
}

Future<FakeApi> open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final api = FakeApi();
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData.dark(),
    home: RequestsScreen(requests: RequestsApi(api), support: SupportApi(api)),
  ));
  await tester.pumpAndSettle();
  return api;
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the queue lists requests and filters on the server',
      (tester) async {
    final api = await open(tester);
    expect(find.text('player1'), findsOneWidget);
    expect(find.text(r'$10.00 waiting to be paid out'), findsOneWidget);
    expect(api.gets.last, contains('status=pending'));
    expect(api.gets.last, contains('ordering=oldest'));

    await tapVisible(tester, find.text('To pay 1'));
    expect(api.gets.last, contains('status=approved'));
    await tapVisible(tester, find.text('Done'));
    expect(api.gets.last, contains('status=completed'));
    await tapVisible(tester, find.text('Rejected'));
    expect(api.gets.last, contains('status=rejected'));

    await tapVisible(tester, find.byTooltip('Filter and sort'));
    await tapVisible(tester, find.text('Points 1'));
    expect(api.gets.last, contains('source=points'));
    await tapVisible(tester, find.byTooltip('Filter and sort'));
    await tapVisible(tester, find.text('Newest first'));
    expect(api.gets.last, contains('ordering=newest'));

    await tapVisible(tester, find.byTooltip('Search requests'));
    await tester.enterText(find.byType(TextField), 'sam smith');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(api.gets.last, contains('search=sam+smith'));
  });

  testWidgets('a request can be reviewed from its card', (tester) async {
    final api = await open(tester);
    await tapVisible(tester, find.text('Approve'));
    expect(api.patches, isEmpty);
    await tapVisible(tester, find.text('Approve request'));
    expect(api.patches.single.$1, '/api/rewards/streak/redemptions/1/');

    api.patches.clear();
    await tapVisible(tester, find.text('Complete payout'));
    await tapVisible(tester, find.text('Complete request'));
    expect(api.patches.single.$1, '/api/points/redemptions/2/');
  });

  testWidgets('approving asks first and sends the note', (tester) async {
    final api = await open(tester);
    await tapVisible(tester, find.text('player1'));
    expect(find.text('1 / 7 verified days'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'looks good');
    await tapVisible(tester, find.text('Approve'));
    expect(api.patches, isEmpty);

    await tapVisible(tester, find.text('Cancel'));
    expect(api.patches, isEmpty);

    await tapVisible(tester, find.text('Approve'));
    await tapVisible(tester, find.text('Approve request'));
    expect(api.patches.single.$1, '/api/rewards/streak/redemptions/1/');
    expect(api.patches.single.$2,
        {'status': 'approved', 'staff_note': 'looks good'});
    // Back on the list.
    expect(find.text('Requests'), findsOneWidget);
  });

  testWidgets('rejecting needs a reason', (tester) async {
    final api = await open(tester);
    await tapVisible(tester, find.text('player1'));
    await tapVisible(tester, find.text('Reject'));

    final confirm = find.widgetWithText(FilledButton, 'Reject request');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tapVisible(tester, find.text('Duplicate request'));
    await tapVisible(tester, confirm);
    expect(api.patches.single.$2,
        {'status': 'rejected', 'staff_note': 'Duplicate request'});
  });

  testWidgets('an approved points request is completed at its own address',
      (tester) async {
    final api = await open(tester);
    await tapVisible(tester, find.text('player2'));
    expect(find.text('Approve'), findsNothing);
    await tapVisible(tester, find.text('Complete payout'));
    await tapVisible(tester, find.text('Complete request'));
    expect(api.patches.single.$1, '/api/points/redemptions/2/');
  });

  testWidgets('a server refusal is shown and the request stays open',
      (tester) async {
    final api = await open(tester);
    api.failure = 'This player no longer has an active 7-day streak bonus.';
    await tapVisible(tester, find.text('player1'));
    await tapVisible(tester, find.text('Approve'));
    await tapVisible(tester, find.text('Approve request'));
    expect(find.textContaining('no longer has an active'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
  });
}
