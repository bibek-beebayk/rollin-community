import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/social.dart';
import 'package:staff_chat/screens/posts/my_posts_screen.dart';
import 'package:staff_chat/screens/posts/post_editor_screen.dart';
import 'package:staff_chat/screens/posts/post_screen.dart';
import 'package:staff_chat/screens/posts/posts_screen.dart';
import 'package:staff_chat/screens/social/connections_screen.dart';
import 'package:staff_chat/screens/social/user_profile_screen.dart';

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

  dynamic _write(String method, String endpoint, dynamic body) {
    writes.add('$method $endpoint');
    bodies[endpoint] = body;
    return _reply(endpoint);
  }

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async =>
      _reply(endpoint);

  @override
  Future<dynamic> post(String endpoint,
          {dynamic body, bool skipAuth = false}) async =>
      _write('POST', endpoint, body);

  @override
  Future<dynamic> patch(String endpoint,
          {dynamic body, bool skipAuth = false}) async =>
      _write('PATCH', endpoint, body);

  @override
  Future<dynamic> delete(String endpoint, {bool skipAuth = false}) async =>
      _write('DELETE', endpoint, null);

  @override
  Future<dynamic> sendForm(
    String method,
    String endpoint, {
    required Map<String, String> fields,
    String fileField = 'file',
    List<String> filePaths = const [],
  }) async =>
      _write(method, endpoint, fields);
}

const me = 1;

Map<String, dynamic> person(int id, String name,
        {String type = 'player', String status = 'none'}) =>
    {
      'id': id,
      'username': name,
      'user_type': type,
      'connection_status': status,
      'can_chat': type != 'staff',
    };

Map<String, dynamic> post(int id, String title, Map<String, dynamic> author) =>
    {
      'id': id,
      'title': title,
      'content': '<p>Body of $title</p>',
      'author': author,
      'images': [],
      'like_count': 2,
      'comment_count': 0,
      'is_liked': false,
      'visibility': 'public',
      'created_at': '2026-12-01T10:00:00Z',
    };

Map<String, dynamic> connection(int id, Map<String, dynamic> from,
        Map<String, dynamic> to, String status) =>
    {'id': id, 'requester': from, 'receiver': to, 'status': status};

Map<String, dynamic> page(List<Map<String, dynamic>> results) => {
      'results': results,
      'meta': {'count': results.length, 'has_more': false},
    };

const discoverPath =
    '/api/social/connections/search/players/?section=not_connected&limit=10&offset=0';
const connectedPath =
    '/api/social/connections/search/players/?section=connected&limit=10&offset=0';

Future<void> open(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(500, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('HTML posts become readable text', () {
    expect(plainText('<p>Tom &amp; Jo</p><p>a &lt; b<br>done</p>'),
        'Tom & Jo\na < b\ndone');
    expect(plainText('2 < 3'), '2 < 3');
  });

  test('only open, non-support chats can be shared to', () {
    final targets = ShareTarget.fromRooms([
      {'id': 1, 'room_type': 'support', 'status': 'OPEN', 'name': 'Support'},
      {
        'id': 2,
        'room_type': 'direct_agent',
        'status': 'OPEN',
        'name': 'x',
        'counterpart': person(9, 'maya', type: 'agent'),
      },
      {'id': 3, 'room_type': 'group', 'status': 'CLOSED', 'name': 'Old'},
      {'id': 4, 'room_type': 'group', 'status': 'OPEN', 'name': 'Club'},
    ]);
    expect(targets.map((t) => t.name), ['maya', 'Club']);
  });

  testWidgets('the feed filters by tab and likes a post', (tester) async {
    final friend = person(2, 'friend');
    final api = FakeApi({
      '/api/posts/feed/': [
        post(10, 'From a friend', friend),
        post(11, 'From the team', person(3, 'rollin', type: 'staff')),
        post(12, 'From a stranger', person(4, 'stranger')),
      ],
      '/api/social/connections/': [
        connection(5, person(me, 'me'), friend, 'accepted'),
      ],
      '/api/posts/10/like/': {'liked': true, 'like_count': 3},
    });
    await open(tester, PostsView(api: api, myId: me));
    expect(find.text('From a stranger'), findsOneWidget);
    expect(find.text('Body of From a friend'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('like-10')));
    await tester.pumpAndSettle();
    expect(api.writes, ['POST /api/posts/10/like/']);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Connections'));
    await tester.pumpAndSettle();
    expect(find.text('From a friend'), findsOneWidget);
    expect(find.text('From a stranger'), findsNothing);

    await tester.tap(find.text('Official'));
    await tester.pumpAndSettle();
    expect(find.text('From the team'), findsOneWidget);
    expect(find.text('From a friend'), findsNothing);
  });

  testWidgets('a failed like is undone', (tester) async {
    final api = FakeApi({
      '/api/posts/feed/': [post(10, 'Hello', person(2, 'friend'))],
      '/api/social/connections/': [],
    });
    await open(tester, PostsView(api: api, myId: me));
    await tester.tap(find.byKey(const ValueKey('like-10')));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
  });

  testWidgets('comments show their replies, and a reply names its parent',
      (tester) async {
    final api = FakeApi({
      '/api/posts/10/': post(10, 'Hello', person(2, 'friend')),
      '/api/posts/10/comments/': [
        {
          'id': 7,
          'author': person(2, 'friend'),
          'content': 'First comment',
          'replies': [
            {
              'id': 8,
              'author': person(me, 'me'),
              'content': 'My answer',
              'replies': [],
            },
          ],
        },
      ],
    });
    await open(tester, PostScreen(api: api, myId: me, postId: 10));
    expect(find.text('First comment'), findsOneWidget);
    expect(find.text('My answer'), findsOneWidget);
    // Only my own comment can be edited or deleted.
    expect(find.byTooltip('Comment options'), findsOneWidget);

    await tester.tap(find.text('Reply').first);
    await tester.pumpAndSettle();
    expect(find.text('Replying to friend'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Nice');
    await tester.tap(find.byTooltip('Send comment'));
    await tester.pumpAndSettle();
    expect(api.bodies['/api/posts/10/comments/'],
        {'content': 'Nice', 'parent': 7});
  });

  testWidgets('publishing sends the text and visibility', (tester) async {
    final api = FakeApi({'/api/posts/': {}});
    await open(tester, PostEditorScreen(api: api));
    await tester.enterText(find.byType(TextField).last, 'My news');
    await tester.tap(find.text('Private'));
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    expect(api.writes, ['POST /api/posts/']);
    expect(api.bodies['/api/posts/'],
        {'title': '', 'raw_content': 'My news', 'visibility': 'private'});
  });

  testWidgets('editing only a title keeps the formatting', (tester) async {
    final api = FakeApi({'/api/posts/10/': {}});
    final original = FeedPost.fromJson(post(10, 'Hello', person(me, 'me')));
    await open(tester, PostEditorScreen(api: api, post: original));
    await tester.enterText(find.byType(TextField).first, 'New title');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(api.writes, ['PATCH /api/posts/10/']);
    expect(api.bodies['/api/posts/10/']['raw_content'], '<p>Body of Hello</p>');
  });

  testWidgets('deleting my post asks first', (tester) async {
    final api = FakeApi({
      '/api/posts/my-posts/': [post(10, 'Mine', person(me, 'me'))],
      '/api/posts/10/': null,
    });
    await open(tester, MyPostsScreen(api: api, myId: me));
    await tester.tap(find.byTooltip('Post options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(api.writes, ['DELETE /api/posts/10/']);
  });

  testWidgets('connections: accept a request, send one, see sent ones',
      (tester) async {
    final myself = person(me, 'me');
    final api = FakeApi({
      '/api/social/connections/': [
        connection(5, person(2, 'asker'), myself, 'pending'),
        connection(6, myself, person(3, 'waiting'), 'pending'),
      ],
      discoverPath: page([person(4, 'newbie')]),
      connectedPath: page([person(7, 'buddy', status: 'connected')]),
      '/api/social/connections/5/accept/': {},
      '/api/social/connections/create/': {},
    });
    await open(tester, ConnectionsScreen(api: api, myId: me));
    expect(find.text('Requests (1)'), findsOneWidget);

    await tester.tap(find.byTooltip('Accept'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(api.writes, [
      'POST /api/social/connections/5/accept/',
      'POST /api/social/connections/create/',
    ]);
    expect(api.bodies['/api/social/connections/create/'],
        {'target_user_id': 4});

    await tester.tap(find.text('Connected'));
    await tester.pumpAndSettle();
    expect(find.text('buddy'), findsOneWidget);

    await tester.tap(find.text('Sent (1)'));
    await tester.pumpAndSettle();
    expect(find.text('waiting'), findsOneWidget);
    expect(find.text('Unsend'), findsOneWidget);
  });

  testWidgets('a profile shows the relationship and only their posts',
      (tester) async {
    final api = FakeApi({
      '/api/social/profiles/2/': person(2, 'friend', status: 'connected'),
      '/api/posts/feed/': [
        post(10, 'Theirs', person(2, 'friend')),
        post(11, 'Someone else', person(4, 'stranger')),
      ],
    });
    await open(tester, UserProfileScreen(api: api, myId: me, userId: 2));
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(find.text('Theirs'), findsOneWidget);
    expect(find.text('Someone else'), findsNothing);
  });
}
