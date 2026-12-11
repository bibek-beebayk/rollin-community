import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/member.dart';
import 'package:staff_chat/screens/staff/activity_log_screen.dart';
import 'package:staff_chat/screens/staff/analytics_screen.dart';
import 'package:staff_chat/services/insights_api.dart';
import 'package:staff_chat/widgets/charts.dart';

class FakeApi extends ApiClient {
  final List<String> gets = [];

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    gets.add(endpoint);
    if (endpoint.startsWith('/api/analytics/dashboard/')) {
      return {
        'kpis': {
          'visits': 1200,
          'unique_visitors': 300,
          'registrations': 12,
          'logins': 90,
          'registration_rate': 4,
          'visit_change_percent': 25,
        },
        'trends': [
          {'date': '2026-12-01', 'visits': 5, 'logins': 2, 'registrations': 1},
          {'date': '2026-12-02', 'visits': 9, 'logins': 4, 'registrations': 0},
        ],
        'top_pages': [
          {'label': '/rewards', 'count': 40}
        ],
        'recent_events': [
          {'event_type': 'page_view', 'path': '/rewards'}
        ],
      };
    }
    if (endpoint.startsWith('/api/analytics/business/')) {
      return {
        'kpis': {
          'paid_out': '125.50',
          'paid_out_change_percent': -10,
          'requests_total': 0,
          'approval_rate': 0.0,
          'median_hours_to_approve': null,
          'oldest_waiting_hours': 72,
        },
        'paid_out_by_day': [
          {'date': '2026-12-01', 'amount': '125.50'}
        ],
        'funnel': [
          {'label': 'Visitors', 'count': 200},
          {'label': 'Registered', 'count': 50},
        ],
        'requests_by_source': [],
        'rejection_reasons': [],
      };
    }
    if (endpoint.startsWith('/api/auth/users/')) {
      return {
        'results': [
          {'username': 'staff1'}
        ]
      };
    }
    return {
      'count': 1,
      'next_offset': null,
      'results': [
        {
          'actor_username': 'staff1',
          'action_label': 'Post hidden',
          'target_label': 'sam · Post #9',
          'detail': 'Spam',
        }
      ],
    };
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester
      .pumpWidget(MaterialApp(theme: ThemeData.dark(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('traffic shows the numbers and filters ask the server',
      (tester) async {
    final api = FakeApi();
    await show(tester, AnalyticsScreen(insights: InsightsApi(api)));
    expect(find.text('1,200'), findsOneWidget);
    expect(find.text('+25% vs before'), findsOneWidget);
    expect(find.text('Highest day: 9 visits'), findsOneWidget);
    expect(find.text('/rewards'), findsWidgets);

    await tap(tester, find.widgetWithText(ChoiceChip, 'Logins'));
    expect(find.text('Highest day: 4 logins'), findsOneWidget);

    await tap(tester, find.text('7 days'));
    expect(api.gets.last, contains('days=7'));
    await tap(tester, find.text('All users'));
    await tap(tester, find.text('Players'));
    expect(api.gets.last, contains('user_type=player'));
  });

  testWidgets('tapping a bar shows that day', (tester) async {
    await show(tester, AnalyticsScreen(insights: InsightsApi(FakeApi())));
    final chart = find.descendant(
        of: find.byType(DailyBars), matching: find.byType(GestureDetector));
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(10, 20));
    await tester.pumpAndSettle();
    expect(find.text('Dec 1: 5 visits'), findsOneWidget);
  });

  testWidgets('business shows payouts and the funnel', (tester) async {
    await show(tester, AnalyticsScreen(insights: InsightsApi(FakeApi())));
    await tap(tester, find.text('Business'));
    expect(find.text('\$125.50'), findsOneWidget);
    expect(find.text('-10% vs before'), findsOneWidget);
    expect(find.text('Oldest waiting 3 days'), findsOneWidget);
    expect(find.text('50 (25%)'), findsOneWidget);
    expect(find.text('No requests in this range.'), findsOneWidget);
  });

  testWidgets('the activity log filters by action and person', (tester) async {
    final api = FakeApi();
    await show(tester, ActivityLogScreen(insights: InsightsApi(api)));
    expect(find.text('staff1 · Post hidden'), findsOneWidget);
    expect(find.text('1 action'), findsOneWidget);

    await tap(tester, find.text('Posts'));
    expect(api.gets.last, contains('action_group=posts'));

    await tap(tester, find.byTooltip('Staff member'));
    await tap(tester, find.text('staff1').last);
    expect(api.gets.last, contains('actor=staff1'));
    expect(api.gets.last, contains('action_group=posts'));
  });

  test('action codes are made readable', () {
    String label(String value) =>
        AuditEntry.fromJson({'action_label': value}).action;
    expect(label('station_joined'), 'Station joined');
    expect(label('Post hidden'), 'Post hidden');
  });

  test('dates are sent as plain days', () async {
    final api = FakeApi();
    await InsightsApi(api)
        .activity(from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 9));
    expect(api.gets.single, contains('date_from=2026-12-01'));
    expect(api.gets.single, contains('date_to=2026-12-09'));
  });
}
