import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/screens/info/announcements_screen.dart';
import 'package:staff_chat/screens/info/delete_account_dialog.dart';
import 'package:staff_chat/screens/info/document_screen.dart';
import 'package:staff_chat/screens/info/faq_screen.dart';
import 'package:staff_chat/screens/info/info_documents.dart';
import 'package:staff_chat/utils/notification_link.dart';

/// Returns canned responses and records writes; never touches the network.
class FakeApi extends ApiClient {
  final Map<String, dynamic> responses;
  final List<String> writes = [];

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
    writes.add('POST $endpoint');
    return null;
  }
}

Map<String, dynamic> announcement(int id, String title, String category,
        {bool pinned = false}) =>
    <String, dynamic>{
      'id': id,
      'title': title,
      'summary': 'Summary $id',
      'content': '<p>Full <b>text</b> $id</p>',
      'category': category,
      'category_label': category,
      'is_pinned': pinned,
      'is_read': false,
      'published_at': '2026-01-01T00:00:00Z',
    };

Map<String, dynamic> faq(int id, String question, String category,
        {bool featured = false}) =>
    <String, dynamic>{
      'id': id,
      'question': question,
      'answer': '<p>Answer $id</p>',
      'category': category,
      'category_label': category,
      'is_featured': featured,
    };

Future<void> show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('each notification link opens the matching screen', () {
    expect(pushDestination({'link': 'https://x.test/chat?room_id=4'}),
        (screen: PushScreen.chat, id: 4));
    expect(pushDestination({'link': 'https://x.test/posts/5'}),
        (screen: PushScreen.post, id: 5));
    expect(pushDestination({'link': 'https://x.test/announcements/6'}),
        (screen: PushScreen.announcement, id: 6));
    expect(pushDestination({'link': '/connections/pending'}),
        (screen: PushScreen.connections, id: null));
    expect(pushDestination({'link': 'https://x.test/'}),
        (screen: PushScreen.home, id: null));
    expect(pushDestination({}), (screen: PushScreen.chat, id: null));
  });

  testWidgets('announcements filter by category and mark read on open',
      (tester) async {
    final api = FakeApi({
      '/api/announcements/': [
        announcement(1, 'Server maintenance', 'maintenance', pinned: true),
        announcement(2, 'New reward', 'reward'),
      ],
      '/api/announcements/2/': announcement(2, 'New reward', 'reward'),
    });
    await show(tester, AnnouncementsScreen(api: api));
    expect(find.text('Server maintenance'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Rewards'));
    await tester.pumpAndSettle();
    expect(find.text('Server maintenance'), findsNothing);

    await tester.tap(find.text('New reward'));
    await tester.pumpAndSettle();
    expect(find.text('Full text 2'), findsOneWidget);
    expect(api.writes, ['POST /api/announcements/2/read/']);
  });

  testWidgets('FAQ searches and expands answers', (tester) async {
    final api = FakeApi({
      '/api/faqs/': [
        faq(1, 'How do I earn points?', 'rewards', featured: true),
        faq(2, 'How do I reset my password?', 'account'),
      ],
    });
    await show(tester, FaqScreen(api: api));
    expect(find.text('Featured'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'password');
    await tester.pumpAndSettle();
    expect(find.text('How do I earn points?'), findsNothing);

    await tester.tap(find.text('How do I reset my password?'));
    await tester.pumpAndSettle();
    expect(find.text('Answer 2'), findsOneWidget);
  });

  testWidgets('legal pages show every section', (tester) async {
    await show(tester, const DocumentScreen(document: termsOfService));
    expect(find.text('1. Acceptance of Terms'), findsOneWidget);
    expect(termsOfService.sections, hasLength(7));
    expect(privacyPolicy.sections, hasLength(6));
    expect(communityGuidelines.sections, hasLength(7));
  });

  testWidgets('deleting needs the word DELETE and reports a failure',
      (tester) async {
    var calls = 0;
    await show(tester, Scaffold(body: DeleteAccountDialog(onDelete: () async {
      calls++;
      throw Exception('Failed to delete account.');
    })));
    final button = find.widgetWithText(TextButton, 'Delete forever');
    expect(tester.widget<TextButton>(button).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Failed to delete account.'), findsOneWidget);
  });
}
