import '../utils/json_parse.dart';

/// Turns the HTML some posts are written in into readable text.
String plainText(String html) {
  const entities = {
    '&nbsp;': ' ',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&#39;': "'",
    '&apos;': "'",
    '&amp;': '&',
  };
  var text = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
          RegExp(r'</(p|div|li|h[1-6])>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[a-zA-Z/!][^>]*>'), '');
  // `&amp;` is last so that `&amp;lt;` stays as the text `&lt;`.
  for (final entry in entities.entries) {
    text = text.replaceAll(entry.key, entry.value);
  }
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// The picture fields differ between endpoints.
String? _picture(Map<String, dynamic> json) {
  for (final key in ['profile_thumbnail', 'avatar', 'profile_picture']) {
    final value = asString(json[key]).trim();
    if (value.isNotEmpty) return value;
  }
  return null;
}

/// Another member, as seen in posts, searches and profiles.
class Person {
  final int id;
  final String username;
  final String userType;
  final bool isVerified;
  final String? picture;
  final String headline;
  final DateTime? joinedAt;

  /// none, rejected, pending_outgoing, pending_incoming, connected, blocked
  /// or self.
  final String connectionStatus;
  final bool canChat;

  const Person({
    required this.id,
    required this.username,
    this.userType = 'player',
    this.isVerified = false,
    this.picture,
    this.headline = '',
    this.joinedAt,
    this.connectionStatus = 'none',
    this.canChat = false,
  });

  factory Person.fromJson(Map<String, dynamic> json) => Person(
        id: asInt(json['id']),
        username: asString(json['username'], 'Unknown'),
        userType: asString(json['user_type'], 'player'),
        isVerified: asBool(json['is_verified']),
        picture: _picture(json),
        headline: asString(json['headline']),
        joinedAt: asDate(json['joined_at']),
        connectionStatus: asString(json['connection_status'], 'none'),
        canChat: asBool(json['can_chat']),
      );

  Person withStatus(String status) => Person(
        id: id,
        username: username,
        userType: userType,
        isVerified: isVerified,
        picture: picture,
        headline: headline,
        joinedAt: joinedAt,
        connectionStatus: status,
        canChat: canChat,
      );

  bool get isStaff => userType == 'staff';
}

/// One page of a player search.
class PeoplePage {
  final List<Person> people;
  final int total;
  final bool hasMore;

  const PeoplePage(this.people, {this.total = 0, this.hasMore = false});

  factory PeoplePage.fromJson(Map<String, dynamic> json) {
    final people = asList(json['results'], Person.fromJson);
    final meta = asMap(json['meta']);
    return PeoplePage(people,
        total: asInt(meta['count'], people.length),
        hasMore: asBool(meta['has_more']));
  }
}

/// A connection or connection request between two members.
class Connection {
  final int id;
  final Person requester;
  final Person receiver;
  final String status;

  const Connection({
    required this.id,
    required this.requester,
    required this.receiver,
    required this.status,
  });

  factory Connection.fromJson(Map<String, dynamic> json) => Connection(
        id: asInt(json['id']),
        requester: Person.fromJson(asMap(json['requester'])),
        receiver: Person.fromJson(asMap(json['receiver'])),
        status: asString(json['status']),
      );

  Person other(int myId) => requester.id == myId ? receiver : requester;

  bool isIncoming(int myId) => status == 'pending' && receiver.id == myId;

  bool isOutgoing(int myId) => status == 'pending' && requester.id == myId;
}

class PostImage {
  /// Null for the single legacy image, which can't be removed one by one.
  final int? id;
  final String url;

  const PostImage(this.id, this.url);
}

class FeedPost {
  final int id;
  final String title;

  /// As stored, which may be HTML.
  final String content;
  final List<PostImage> images;
  final String? video;
  final String? link;
  final String linkLabel;
  final String visibility;
  final Person author;
  final DateTime? createdAt;

  // These change while the post is on screen.
  bool isLiked;
  int likeCount;
  int commentCount;

  FeedPost({
    required this.id,
    required this.title,
    required this.content,
    required this.author,
    this.images = const [],
    this.video,
    this.link,
    this.linkLabel = '',
    this.visibility = 'public',
    this.createdAt,
    this.isLiked = false,
    this.likeCount = 0,
    this.commentCount = 0,
  });

  factory FeedPost.fromJson(Map<String, dynamic> json) {
    var images = asList(
        json['images'],
        (item) => PostImage(asIntOrNull(item['id']), asString(item['image'])))
      ..removeWhere((image) => image.url.isEmpty);
    final single = asString(json['image']).trim();
    if (images.isEmpty && single.isNotEmpty) {
      images = [PostImage(null, single)];
    }
    final video = asString(json['video']).trim();
    final ctaLink = asString(json['cta_link']).trim();
    final link = ctaLink.isNotEmpty ? ctaLink : asString(json['link']).trim();
    return FeedPost(
      id: asInt(json['id']),
      title: asString(json['title']),
      content: asString(json['content']),
      author: Person.fromJson(asMap(json['author'])),
      images: images,
      video: video.isEmpty ? null : video,
      link: link.isEmpty ? null : link,
      linkLabel: asString(json['cta_label']),
      visibility: asString(json['visibility'], 'public'),
      createdAt: asDate(json['created_at']),
      isLiked: asBool(json['is_liked']),
      likeCount: asInt(json['like_count']),
      commentCount: asInt(json['comment_count']),
    );
  }

  String get text => plainText(content);
}

class PostComment {
  final int id;
  final Person author;
  final String content;
  final DateTime? createdAt;
  final List<PostComment> replies;

  const PostComment({
    required this.id,
    required this.author,
    required this.content,
    this.createdAt,
    this.replies = const [],
  });

  factory PostComment.fromJson(Map<String, dynamic> json) => PostComment(
        id: asInt(json['id']),
        author: Person.fromJson(asMap(json['author'])),
        content: asString(json['content']),
        createdAt: asDate(json['created_at']),
        replies: asList(json['replies'], PostComment.fromJson),
      );

  /// This comment and everything under it.
  int get size => replies.fold(1, (total, reply) => total + reply.size);
}

/// A chat a post can be shared into.
class ShareTarget {
  final int roomId;
  final String name;
  final String subtitle;
  final String? picture;

  const ShareTarget(this.roomId, this.name, this.subtitle, this.picture);

  /// The same chats the website offers: open, and not the support chat.
  static List<ShareTarget> fromRooms(dynamic rooms) {
    final all = asList(rooms, (room) => room);
    return [
      for (final room in all)
        if (room['room_type'] != 'support' &&
            asString(room['status'], 'OPEN') == 'OPEN')
          _fromRoom(room),
    ];
  }

  static ShareTarget _fromRoom(Map<String, dynamic> room) {
    final other = asMap(room['counterpart']);
    final isGroup = room['room_type'] == 'group';
    return ShareTarget(
      asInt(room['id']),
      !isGroup && other.isNotEmpty
          ? asString(other['username'], 'Chat')
          : asString(room['name'], 'Chat'),
      isGroup
          ? '${asInt(room['group_member_count'])} members'
          : (other['user_type'] == 'agent' ? 'Agent chat' : 'Player chat'),
      isGroup ? null : _picture(other),
    );
  }
}
