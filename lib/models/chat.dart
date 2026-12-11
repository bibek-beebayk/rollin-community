import 'dart:convert';

import '../utils/json_parse.dart';
import 'social.dart';

const _sharePrefix = 'POST_SHARE::';

/// A post sent into a chat. The server stores it as a marked-up message.
class PostShare {
  final int postId;
  final String title;
  final String excerpt;
  final String imageUrl;
  final String author;

  const PostShare({
    required this.postId,
    this.title = '',
    this.excerpt = '',
    this.imageUrl = '',
    this.author = '',
  });

  /// Null for an ordinary message.
  static PostShare? parse(String content) {
    if (!content.startsWith(_sharePrefix)) return null;
    try {
      final json = asMap(jsonDecode(content.substring(_sharePrefix.length)));
      final id = asIntOrNull(json['post_id']);
      if (id == null) return null;
      return PostShare(
        postId: id,
        title: asString(json['title']),
        excerpt: plainText(asString(json['excerpt'])),
        imageUrl: asString(json['image_url']),
        author: asString(json['author_username']),
      );
    } on FormatException {
      return null;
    }
  }
}

/// A message as a single line, for chat lists, replies and pins.
String messagePreview(String content) {
  // The server cuts previews short, so the rest may not be readable.
  if (!content.startsWith(_sharePrefix)) return content;
  final title = PostShare.parse(content)?.title ?? '';
  return title.isEmpty ? 'Shared a post' : 'Shared a post: $title';
}

class Story {
  final int id;
  final String media;
  final String caption;
  final DateTime? createdAt;
  final bool isViewed;

  const Story({
    required this.id,
    required this.media,
    this.caption = '',
    this.createdAt,
    this.isViewed = false,
  });

  factory Story.fromJson(Map<String, dynamic> json) => Story(
        id: asInt(json['id']),
        media: asString(json['media']),
        caption: asString(json['caption']),
        createdAt: asDate(json['created_at']),
        isViewed: asBool(json['is_viewed']),
      );
}

/// One person's active stories.
class StoryGroup {
  final Person author;
  final List<Story> stories;
  final bool hasUnviewed;
  final bool isOwn;

  const StoryGroup({
    required this.author,
    required this.stories,
    this.hasUnviewed = false,
    this.isOwn = false,
  });

  factory StoryGroup.fromJson(Map<String, dynamic> json) => StoryGroup(
        author: Person.fromJson(asMap(json['author'])),
        stories: asList(json['stories'], Story.fromJson),
        hasUnviewed: asBool(json['has_unviewed']),
        isOwn: asBool(json['is_own']),
      );

  /// Where to start watching: the first story not seen yet.
  int get firstUnviewed {
    if (isOwn) return 0;
    final index = stories.indexWhere((story) => !story.isViewed);
    return index < 0 ? 0 : index;
  }
}

/// A group in the directory.
class GroupListing {
  final int id;
  final String name;
  final String description;
  final int members;

  /// none, pending, rejected, member or admin.
  final String relation;

  const GroupListing({
    required this.id,
    required this.name,
    this.description = '',
    this.members = 0,
    this.relation = 'none',
  });

  factory GroupListing.fromJson(Map<String, dynamic> json) => GroupListing(
        id: asInt(json['id']),
        name: asString(json['name'], 'Group'),
        description: asString(json['group_description']),
        members: asInt(json['member_count']),
        relation: asString(json['relation'], 'none'),
      );
}
