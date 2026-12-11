import '../api/api_client.dart';
import '../models/chat.dart';
import '../models/room.dart';
import '../models/social.dart';
import '../utils/json_parse.dart';

const maxPostImages = 5;

/// Posts, comments and connections.
class SocialApi {
  final ApiClient api;

  const SocialApi(this.api);

  Future<dynamic> _get(String endpoint) async =>
      unwrapData(await api.get(endpoint));

  Future<dynamic> _post(String endpoint, [Map<String, dynamic>? body]) async =>
      unwrapData(await api.post(endpoint, body: body ?? <String, dynamic>{}));

  // Posts

  Future<List<FeedPost>> feed() async =>
      asList(await _get('/api/posts/feed/'), FeedPost.fromJson);

  Future<List<FeedPost>> myPosts() async =>
      asList(await _get('/api/posts/my-posts/'), FeedPost.fromJson);

  /// The server has no per-author list, so the website filters the feed too.
  Future<List<FeedPost>> postsBy(int userId) async =>
      (await feed()).where((post) => post.author.id == userId).toList();

  Future<FeedPost> post(int id) async =>
      FeedPost.fromJson(asMap(await _get('/api/posts/$id/')));

  /// Creates a post, or updates it when [id] is given.
  Future<void> savePost({
    int? id,
    required String title,
    required String content,
    required String visibility,
    List<String> imagePaths = const [],
    Set<int> removeImageIds = const {},
  }) async {
    await api.sendForm(
      id == null ? 'POST' : 'PATCH',
      id == null ? '/api/posts/' : '/api/posts/$id/',
      fields: {
        'title': title,
        'raw_content': content,
        'visibility': visibility,
        if (removeImageIds.isNotEmpty)
          'remove_image_ids': removeImageIds.join(','),
      },
      fileField: 'images',
      filePaths: imagePaths,
    );
  }

  Future<void> deletePost(int id) async => api.delete('/api/posts/$id/');

  /// Likes or unlikes, updating [post] right away and undoing it on failure.
  Future<void> toggleLike(FeedPost post, void Function() changed) async {
    final wasLiked = post.isLiked;
    final count = post.likeCount;
    post.isLiked = !wasLiked;
    post.likeCount = count + (wasLiked ? -1 : 1);
    changed();
    try {
      final result = asMap(await _post('/api/posts/${post.id}/like/'));
      post.isLiked = asBool(result['liked']);
      post.likeCount = asInt(result['like_count'], post.likeCount);
      changed();
    } catch (_) {
      post.isLiked = wasLiked;
      post.likeCount = count;
      changed();
      rethrow;
    }
  }

  // Comments

  Future<List<PostComment>> comments(int postId) async =>
      asList(await _get('/api/posts/$postId/comments/'), PostComment.fromJson);

  Future<void> addComment(int postId, String content, {int? parentId}) =>
      _post('/api/posts/$postId/comments/',
          {'content': content, 'parent': parentId});

  Future<void> editComment(int postId, int commentId, String content) async =>
      api.patch('/api/posts/$postId/comments/$commentId/',
          body: {'content': content});

  Future<void> deleteComment(int postId, int commentId) async =>
      api.delete('/api/posts/$postId/comments/$commentId/');

  // Sharing

  Future<List<ShareTarget>> shareTargets() async =>
      ShareTarget.fromRooms(await _get('/api/rooms/'));

  /// Returns how many chats received the post.
  Future<int> share(int postId, List<int> roomIds) async {
    final result = asMap(await _post(
        '/api/posts/$postId/share-to-chats/', {'room_ids': roomIds}));
    return asInt(result['shared_to_count']);
  }

  // Connections

  Future<List<Connection>> connections() async =>
      asList(await _get('/api/social/connections/'), Connection.fromJson);

  /// [section] is `connected` or `not_connected`.
  Future<PeoplePage> searchPlayers(String section,
      {String query = '', int offset = 0}) async {
    final params = Uri(queryParameters: {
      'section': section,
      'limit': '10',
      'offset': '$offset',
      if (query.isNotEmpty) 'q': query,
    }).query;
    return PeoplePage.fromJson(asMap(
        await _get('/api/social/connections/search/players/?$params')));
  }

  Future<Person> profile(int userId) async => Person.fromJson(
      asMap(await _get('/api/social/profiles/$userId/')));

  Future<void> connect(int userId) =>
      _post('/api/social/connections/create/', {'target_user_id': userId});

  /// Removes a connection, or withdraws a request you sent.
  Future<void> disconnect(int userId) =>
      _post('/api/social/connections/disconnect/', {'target_user_id': userId});

  Future<void> accept(int connectionId) =>
      _post('/api/social/connections/$connectionId/accept/');

  Future<void> reject(int connectionId) =>
      _post('/api/social/connections/$connectionId/reject/');

  // Message requests

  Future<List<Room>> messageRequests() async =>
      asList(await _get('/api/rooms/message-requests/'), Room.fromJson);

  Future<void> answerRequest(int roomId, {required bool accept}) => _post(
      '/api/rooms/$roomId/request/respond/',
      {'action': accept ? 'accept' : 'reject'});

  // Groups

  Future<List<GroupListing>> groups([String query = '']) async {
    final suffix =
        query.isEmpty ? '' : '?${Uri(queryParameters: {'q': query}).query}';
    return asList(
        await _get('/api/groups/discover/$suffix'), GroupListing.fromJson);
  }

  Future<void> joinGroup(int roomId) =>
      _post('/api/groups/$roomId/join-requests/');

  // Stories

  Future<List<StoryGroup>> stories() async =>
      asList(await _get('/api/stories/'), StoryGroup.fromJson)
        ..removeWhere((group) => group.stories.isEmpty);

  Future<void> postStory(String imagePath, String caption) async =>
      api.sendForm('POST', '/api/stories/',
          fields: {'caption': caption},
          fileField: 'media',
          filePaths: [imagePath]);

  Future<void> markStoryViewed(int storyId) =>
      _post('/api/stories/$storyId/view/');

  Future<void> deleteStory(int storyId) async =>
      api.delete('/api/stories/$storyId/');

  /// Opens the direct chat with someone, creating it if needed.
  Future<Room> directChat(Person person) async {
    final data = person.userType == 'agent'
        ? await _post('/api/rooms/direct/start/', {'agent_id': person.id})
        : await _post(
            '/api/rooms/direct/player/start/', {'player_id': person.id});
    return Room.fromJson(asMap(data));
  }
}
