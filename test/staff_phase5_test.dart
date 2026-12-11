import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/screens/staff/members_screen.dart';
import 'package:staff_chat/services/members_api.dart';
import 'package:staff_chat/services/requests_api.dart';
import 'package:staff_chat/services/support_api.dart';

class FakeApi extends ApiClient {
  final List<String> gets = [];
  final List<(String, Object?)> writes = [];
  final List<Map<String, dynamic>> notes = [];
  bool active = true;
  String userType = 'player';

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    gets.add(endpoint);
    if (endpoint.startsWith('/api/auth/users/')) {
      return {
        'status': 'success',
        'data': {
          'results': [
            {
              'id': 5,
              'username': 'sam',
              'display_name': 'Sam Smith',
              'email': 'sam@example.test',
              'user_type': userType,
              'is_active': active,
            }
          ],
          'meta': {'filtered_count': 1, 'has_more': false},
        },
      };
    }
    if (endpoint.endsWith('/notes/')) return notes;
    if (endpoint.contains('/requests/')) {
      return {'results': [], 'next_offset': null};
    }
    if (endpoint.contains('activity-log')) {
      return {
        'results': [
          {
            'actor_username': 'staff1',
            'action_label': 'Note added',
            'target_label': 'sam',
          }
        ],
      };
    }
    return {
      'id': 5,
      'username': 'sam',
      'email': 'sam@example.test',
      'user_type': userType,
      'is_active': active,
      'is_test_user': false,
      'streak': {'current_streak': 3, 'target_days': 7},
      'rewards': {
        'lifetime_paid': '20.00',
        'counts': {'paid': 2},
      },
    };
  }

  @override
  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    writes.add((endpoint, body));
    if (endpoint.endsWith('/deactivate/')) active = false;
    if (endpoint.endsWith('/notes/')) {
      notes.add({'author_username': 'staff1', 'body': body['body']});
    }
    return {};
  }

  @override
  Future<dynamic> patch(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    writes.add((endpoint, body));
    return {};
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<FakeApi> open(WidgetTester tester, {FakeApi? fake}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final api = fake ?? FakeApi();
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData.dark(),
    home: MembersScreen(
      members: MembersApi(api),
      requests: RequestsApi(api),
      support: SupportApi(api),
      myId: 1,
    ),
  ));
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('the list searches, filters and sorts on the server',
      (tester) async {
    final api = await open(tester);
    expect(find.text('Sam Smith'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // How many match.

    await tap(tester, find.text('New this week'));
    expect(api.gets.last, contains('joined=7d'));
    await tap(tester, find.text('All'));
    expect(api.gets.last, isNot(contains('joined=7d')));

    await tap(tester, find.byTooltip('Filters'));
    await tap(tester, find.text('Never logged in').last);
    await tap(tester, find.text('Test users only'));
    await tap(tester, find.text('Show members'));
    expect(api.gets.last, contains('login=never'));
    expect(api.gets.last, contains('status=test'));
    expect(find.text('2'), findsOneWidget); // Filters in use.

    await tap(tester, find.byTooltip('Sort'));
    await tap(tester, find.text('Name A–Z'));
    expect(api.gets.last, contains('ordering=name_asc'));

    await tester.enterText(find.byType(TextField), 'sam');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(api.gets.last, contains('search=sam'));
  });

  testWidgets('the member page shows account facts and history',
      (tester) async {
    await open(tester);
    await tap(tester, find.text('Sam Smith'));
    expect(find.text('3 / 7 days'), findsOneWidget);

    await tap(tester, find.text('History'));
    expect(find.text('staff1 · Note added'), findsOneWidget);
    await tap(tester, find.text('Requests'));
    expect(find.textContaining('No redemption requests'), findsOneWidget);
  });

  testWidgets('a note is saved and listed', (tester) async {
    final api = await open(tester);
    await tap(tester, find.text('Sam Smith'));
    await tap(tester, find.text('Notes'));
    await tester.enterText(find.byType(TextField), 'Called about a bonus');
    await tester.pump();
    await tap(tester, find.text('Save note'));
    expect(api.writes.single.$1, '/api/auth/staff/users/5/notes/');
    expect(find.text('Called about a bonus'), findsOneWidget);
  });

  testWidgets('deactivating needs a reason', (tester) async {
    final api = await open(tester);
    await tap(tester, find.text('Sam Smith'));
    await tap(tester, find.byTooltip('Account actions'));
    await tap(tester, find.text('Deactivate account'));

    final confirm = find.widgetWithText(FilledButton, 'Deactivate');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Spam');
    await tester.pump();
    await tap(tester, confirm);

    expect(api.writes.single.$1, '/api/auth/staff/users/5/deactivate/');
    expect(api.writes.single.$2, {'reason': 'Spam'});
    expect(find.text('Deactivated'), findsOneWidget);

    // Going back reloads the list.
    final before = api.gets.length;
    await tap(tester, find.byType(BackButton));
    expect(api.gets.length, greaterThan(before));
  });

  testWidgets('marking a test user asks first', (tester) async {
    final api = await open(tester);
    await tap(tester, find.text('Sam Smith'));
    await tap(tester, find.byTooltip('Account actions'));
    await tap(tester, find.text('Mark as test user'));
    expect(api.writes, isEmpty);
    await tap(tester, find.text('Mark as test'));
    expect(api.writes.single.$2, {'is_test_user': true});
  });

  testWidgets('staff accounts cannot be deactivated', (tester) async {
    await open(tester, fake: FakeApi()..userType = 'staff');
    await tap(tester, find.text('Sam Smith'));
    await tap(tester, find.byTooltip('Account actions'));
    expect(find.text('Deactivate account'), findsNothing);
  });
}
