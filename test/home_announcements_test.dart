import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/widgets/home_announcements.dart';

class _FakeApi extends ApiClient {
  List<Map<String, dynamic>> items;

  _FakeApi(this.items);

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    if (endpoint != '/api/announcements/') {
      throw Exception('unexpected $endpoint');
    }
    return {'status': 'success', 'data': items};
  }
}

void main() {
  Widget app(_FakeApi api, {int generation = 0}) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeAnnouncements(api: api, generation: generation),
          ),
        ),
      );

  testWidgets('shows the first three announcements', (tester) async {
    await tester.pumpWidget(app(_FakeApi([
      for (var i = 1; i <= 4; i++) {'id': i, 'title': 'News $i'},
    ])));
    await tester.pumpAndSettle();

    expect(find.text('Announcements'), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      expect(find.text('News $i'), findsOneWidget);
    }
    expect(find.text('News 4'), findsNothing);
  });

  testWidgets('shows nothing when there are no announcements',
      (tester) async {
    await tester.pumpWidget(app(_FakeApi([])));
    await tester.pumpAndSettle();

    expect(find.text('Announcements'), findsNothing);
  });

  testWidgets('a new announcement appears after a refresh', (tester) async {
    final api = _FakeApi([]);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();

    api.items = [
      {'id': 9, 'title': 'Version 3 is here'}
    ];
    await tester.pumpWidget(app(api, generation: 1));
    await tester.pumpAndSettle();

    expect(find.text('Version 3 is here'), findsOneWidget);
  });
}
