import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/chat.dart';
import 'package:staff_chat/models/room.dart';
import 'package:staff_chat/providers/chat_provider.dart';
import 'package:staff_chat/screens/chat/browse_groups_screen.dart';
import 'package:staff_chat/screens/chat/new_message_screen.dart';
import 'package:staff_chat/screens/chat/player_chat_tab.dart';
import 'package:staff_chat/screens/chat/shared_post_card.dart';
import 'package:staff_chat/screens/chat/story_viewer_screen.dart';

/// Returns canned responses and records writes; never touches the network.
class FakeApi extends ApiClient {
  final Map<String, dynamic> responses;
  final List<String> writes = [];
  final Map<String, dynamic> bodies = {};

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
    bodies[endpoint] = body;
    return _reply(endpoint);
  }

  @override
  Future<dynamic> delete(String endpoint, {bool skipAuth = false}) async {
    writes.add('DELETE $endpoint');
    return null;
  }
}

const me = 1;

const share =
    'POST_SHARE::{"post_id":10,"title":"Big news","excerpt":"Read this","author_username":"maya","image_url":null}';

Map<String, dynamic> room(int id, String type,
        {String? other, String? preview, String direction = 'none'}) =>
    <String, dynamic>{
      'id': id,
      'name': type == 'group' ? 'Lucky Club' : 'room $id',
      'room_type': type,
      'status': 'OPEN',
      'counterpart': other == null
          ? null
          : <String, dynamic>{'id': 50 + id, 'username': other},
      'last_message_preview': preview,
      'message_request_direction': direction,
      'unread_count': 0,
    };

Map<String, dynamic> storyGroup(int authorId, String name, List<int> ids,
        {bool own = false}) =>
    {
      'author': {'id': authorId, 'username': name},
      'is_own': own,
      'has_unviewed': !own,
      'stories': [
        for (final id in ids)
          {'id': id, 'media': '', 'caption': 'Story $id', 'is_viewed': false},
      ],
    };

FakeApi chatApi() => FakeApi({
      '/api/rooms/': [
        room(1, 'support'),
        room(2, 'direct_agent', other: 'buddy', preview: share),
        room(3, 'group', preview: 'See you all'),
      ],
      '/api/rooms/message-requests/': [
        room(4, 'direct_agent', other: 'stranger', direction: 'incoming'),
      ],
      '/api/stories/': [
        storyGroup(2, 'buddy', [7]),
      ],
      '/api/rooms/4/request/respond/': {},
    });

Future<void> open(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(500, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) => ChatProvider(),
    child: MaterialApp(home: screen),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('shared posts are recognised, and ordinary messages are left alone', () {
    final parsed = PostShare.parse(share)!;
    expect(parsed.postId, 10);
    expect(parsed.title, 'Big news');
    expect(messagePreview(share), 'Shared a post: Big news');
    // The server cuts long previews off.
    expect(messagePreview('POST_SHARE::{"post_id":10,"ti...'), 'Shared a post');
    expect(PostShare.parse('hello'), isNull);
    expect(messagePreview('hello'), 'hello');
  });

  test('a room reads its preview and request direction', () {
    final parsed = Room.fromJson(
        room(4, 'direct_agent', other: 'x', preview: 'hi', direction: 'incoming'));
    expect(parsed.lastMessagePreview, 'hi');
    expect(parsed.requestDirection, 'incoming');
  });

  testWidgets('a shared post shows as a card', (tester) async {
    await open(
        tester, Scaffold(body: SharedPostCard(PostShare.parse(share)!)));
    expect(find.text('Big news'), findsOneWidget);
    expect(find.text('Post by maya'), findsOneWidget);
    expect(find.textContaining('POST_SHARE'), findsNothing);
  });

  testWidgets('the chat tab has sections and search', (tester) async {
    await open(tester,
        PlayerChatView(api: chatApi(), myId: me, username: 'me'));
    expect(find.text('Rollin Support'), findsOneWidget);
    expect(find.text('Requests (1)'), findsOneWidget);
    expect(find.text('Chats'), findsOneWidget);
    expect(find.text('Groups'), findsOneWidget);
    expect(find.text('Shared a post: Big news'), findsOneWidget);
    // Once in the story row and once in the chat list.
    expect(find.text('buddy'), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'lucky');
    await tester.pumpAndSettle();
    expect(find.text('Lucky Club'), findsOneWidget);
    expect(find.text('Requests (1)'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No chats match “zzz”.'), findsOneWidget);
  });

  testWidgets('accepting a message request', (tester) async {
    final api = chatApi();
    await open(tester, PlayerChatView(api: api, myId: me, username: 'me'));
    await tester.tap(find.byTooltip('Accept'));
    await tester.pumpAndSettle();
    expect(api.writes, ['POST /api/rooms/4/request/respond/']);
    expect(api.bodies['/api/rooms/4/request/respond/'], {'action': 'accept'});
  });

  testWidgets('new message lists players', (tester) async {
    final api = FakeApi({
      '/api/social/connections/search/players/?section=all&limit=10&offset=0': {
        'results': [
          {'id': 2, 'username': 'buddy', 'connection_status': 'connected'},
        ],
        'meta': {'count': 1, 'has_more': false},
      },
    });
    await open(tester, NewMessageScreen(api: api));
    expect(find.text('buddy'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('joining a group', (tester) async {
    final api = FakeApi({
      '/api/groups/discover/': [
        {'id': 3, 'name': 'Lucky Club', 'member_count': 4, 'relation': 'none'},
        {'id': 4, 'name': 'Old Club', 'member_count': 9, 'relation': 'member'},
      ],
      '/api/groups/3/join-requests/': {},
    });
    await open(tester, BrowseGroupsScreen(api: api));
    expect(find.text('Joined'), findsOneWidget);
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(api.writes, ['POST /api/groups/3/join-requests/']);
  });

  testWidgets('watching stories marks them seen and moves on', (tester) async {
    final api = FakeApi({
      '/api/stories/7/view/': {},
      '/api/stories/8/view/': {},
    });
    final groups = [
      StoryGroup.fromJson(storyGroup(2, 'buddy', [7, 8])),
    ];
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: StoryViewerScreen(api: api, groups: groups)));
    await tester.pump();
    expect(find.text('Story 7'), findsOneWidget);
    // Only your own stories can be deleted.
    expect(find.byTooltip('Delete story'), findsNothing);

    await tester.tapAt(const Offset(400, 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Story 8'), findsOneWidget);
    expect(api.writes,
        ['POST /api/stories/7/view/', 'POST /api/stories/8/view/']);
  });

  testWidgets('deleting your last story closes the viewer', (tester) async {
    final api = FakeApi({});
    final groups = [
      StoryGroup.fromJson(storyGroup(me, 'me', [9], own: true)),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      StoryViewerScreen(api: api, groups: groups))),
          child: const Text('watch'),
        ),
      ),
    ));
    await tester.tap(find.text('watch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Delete story'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(api.writes, ['DELETE /api/stories/9/']);
    expect(find.text('watch'), findsOneWidget);
  });
}
