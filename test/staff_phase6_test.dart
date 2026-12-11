import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/content.dart';
import 'package:staff_chat/screens/staff/announcements_manage_screen.dart';
import 'package:staff_chat/screens/staff/faqs_manage_screen.dart';
import 'package:staff_chat/screens/staff/moderation_screen.dart';
import 'package:staff_chat/services/content_api.dart';

class FakeApi extends ApiClient {
  final List<String> gets = [];

  /// (method, endpoint, body)
  final List<(String, String, Object?)> writes = [];

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async {
    gets.add(endpoint);
    if (endpoint.startsWith('/api/posts/staff/')) {
      return {
        'results': [
          {
            'id': 9,
            'author': {'id': 5, 'username': 'sam'},
            'excerpt': 'Buy my stuff',
            'is_active': true,
            'is_pinned': false,
          }
        ],
        'next_offset': null,
        'counts': {'pinned': 0, 'hidden': 2},
      };
    }
    if (endpoint.startsWith('/api/announcements/manage/')) {
      return [
        {
          'id': 3,
          'title': 'Weekend bonus',
          'content': '<p><strong>Double</strong> points</p>',
          'is_published': false,
          'status': 'draft',
          'notify_on_publish': true,
        }
      ];
    }
    return [
      {
        'id': 4,
        'question': 'How do I redeem?',
        'answer': '<p>Open <b>Rewards</b></p>',
        'is_published': true,
      }
    ];
  }

  @override
  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    writes.add(('POST', endpoint, body));
    return {};
  }

  @override
  Future<dynamic> patch(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    writes.add(('PATCH', endpoint, body));
    return {};
  }

  @override
  Future<dynamic> delete(String endpoint, {bool skipAuth = false}) async {
    writes.add(('DELETE', endpoint, null));
    return null;
  }

  @override
  Future<dynamic> sendForm(String method, String endpoint,
      {required Map<String, String> fields,
      String fileField = 'file',
      List<String> filePaths = const []}) async {
    writes.add((method, endpoint, fields));
    return {};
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
  testWidgets('hiding a post needs a reason', (tester) async {
    final api = FakeApi();
    await show(tester, ModerationScreen(content: ContentApi(api), myId: 1));
    expect(find.text('Buy my stuff'), findsOneWidget);
    expect(find.text('Hidden (2)'), findsOneWidget);

    await tap(tester, find.byTooltip('Moderate'));
    await tap(tester, find.text('Hide'));
    final confirm = find.widgetWithText(FilledButton, 'Hide post');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Spam');
    await tester.pump();
    await tap(tester, confirm);

    expect(api.writes.single.$2, '/api/posts/9/staff-action/');
    expect(api.writes.single.$3, {'action': 'hide', 'reason': 'Spam'});
  });

  testWidgets('post tabs ask the server', (tester) async {
    final api = FakeApi();
    await show(tester, ModerationScreen(content: ContentApi(api), myId: 1));
    await tap(tester, find.text('Hidden (2)'));
    expect(api.gets.last, contains('tab=hidden'));
  });

  testWidgets('publishing an announcement warns about the notification',
      (tester) async {
    final api = FakeApi();
    await show(
        tester, AnnouncementsManageScreen(content: ContentApi(api)));
    await tap(tester, find.byTooltip('Actions'));
    await tap(tester, find.text('Publish now'));
    expect(find.textContaining('members will be notified'), findsOneWidget);
    expect(api.writes, isEmpty);
    await tap(tester, find.widgetWithText(FilledButton, 'Publish'));
    expect(api.writes.single.$2, '/api/announcements/3/publish/');
  });

  testWidgets('editing keeps formatting unless the text changes',
      (tester) async {
    final api = FakeApi();
    await show(
        tester, AnnouncementsManageScreen(content: ContentApi(api)));
    await tap(tester, find.text('Weekend bonus'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Title'), 'Weekend bonus!');
    await tap(tester, find.widgetWithText(FilledButton, 'Save draft'));

    final (method, endpoint, body) = api.writes.single;
    expect(method, 'PATCH');
    expect(endpoint, '/api/announcements/3/');
    final fields = body as Map<String, String>;
    expect(fields['title'], 'Weekend bonus!');
    expect(fields['is_published'], 'false');
    expect(fields.containsKey('content'), isFalse);
  });

  testWidgets('a new announcement that notifies is confirmed first',
      (tester) async {
    final api = FakeApi();
    await show(
        tester, AnnouncementsManageScreen(content: ContentApi(api)));
    await tap(tester, find.text('New'));
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Hello');
    await tester.enterText(
        find.widgetWithText(TextField, 'Message'), 'One <two>');
    await tap(tester, find.text('Notify members'));
    await tap(tester, find.widgetWithText(FilledButton, 'Publish'));
    expect(api.writes, isEmpty);
    await tap(tester, find.text('Publish & notify'));

    final fields = api.writes.single.$3 as Map<String, String>;
    expect(api.writes.single.$1, 'POST');
    expect(fields['content'], '<p>One &lt;two&gt;</p>');
    expect(fields['notify_on_publish'], 'true');
    expect(fields['published_at'], isNotEmpty);
  });

  testWidgets('FAQs can be added and deleted', (tester) async {
    final api = FakeApi();
    await show(tester, FaqsManageScreen(content: ContentApi(api)));

    await tap(tester, find.byTooltip('Delete'));
    expect(api.writes, isEmpty);
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(api.writes.single.$2, '/api/faqs/4/');

    await tap(tester, find.text('New'));
    await tester.enterText(find.widgetWithText(TextField, 'Question'), 'Why?');
    await tester.enterText(find.widgetWithText(TextField, 'Answer'), 'Because');
    await tap(tester, find.widgetWithText(FilledButton, 'Save FAQ'));
    final body = api.writes.last.$3 as Map<String, dynamic>;
    expect(api.writes.last.$2, '/api/faqs/');
    expect(body['answer'], '<p>Because</p>');
  });

  test('typed text becomes safe HTML', () {
    expect(textToHtml('a\nb\n\nc & d'), '<p>a<br>b</p><p>c &amp; d</p>');
    expect(textToHtml('  '), '');
  });
}
