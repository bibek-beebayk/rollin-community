import '../utils/json_parse.dart';
import 'social.dart' show plainText;

/// A post as the staff moderation list shows it.
class StaffPost {
  final int id;
  final String author;
  final String excerpt;
  final int likes;
  final int comments;
  final bool isPinned;

  /// False when staff have hidden it.
  final bool isVisible;
  final DateTime? createdAt;

  const StaffPost({
    required this.id,
    required this.author,
    required this.excerpt,
    this.likes = 0,
    this.comments = 0,
    this.isPinned = false,
    this.isVisible = true,
    this.createdAt,
  });

  factory StaffPost.fromJson(Map<String, dynamic> json) => StaffPost(
        id: asInt(json['id']),
        author: asString(asMap(json['author'])['username']),
        excerpt: asString(json['excerpt']),
        likes: asInt(json['likes_count']),
        comments: asInt(json['comments_count']),
        isPinned: asBool(json['is_pinned']),
        isVisible: json['is_active'] != false,
        createdAt: asDate(json['created_at']),
      );
}

class StaffPostPage {
  final List<StaffPost> results;
  final int? nextOffset;
  final int pinnedCount;
  final int hiddenCount;

  const StaffPostPage({
    required this.results,
    this.nextOffset,
    this.pinnedCount = 0,
    this.hiddenCount = 0,
  });

  factory StaffPostPage.fromJson(Map<String, dynamic> json) {
    final counts = asMap(json['counts']);
    return StaffPostPage(
      results: asList(json['results'], StaffPost.fromJson),
      nextOffset: asIntOrNull(json['next_offset']),
      pinnedCount: asInt(counts['pinned']),
      hiddenCount: asInt(counts['hidden']),
    );
  }
}

const announcementCategories = {
  'general': 'General',
  'event': 'Event',
  'reward': 'Reward',
  'maintenance': 'Maintenance',
  'security': 'Security',
  'vip': 'VIP',
};

const audiences = {
  'all': 'All members',
  'players': 'Players',
  'agents': 'Agents',
  'staff': 'Staff',
};

const priorities = {
  'normal': 'Normal',
  'important': 'Important',
  'urgent': 'Urgent',
};

const faqCategories = {
  'general': 'General',
  'account': 'Account',
  'community': 'Community',
  'rewards': 'Rewards',
  'events': 'Events',
  'security': 'Security',
  'technical': 'Technical',
};

/// An announcement with everything needed to manage it.
class StaffAnnouncement {
  final int id;
  final String title;
  final String summary;

  /// HTML, as the website writes it.
  final String content;
  final String? coverImage;
  final String category;
  final String audience;
  final String priority;
  final bool isPinned;
  final bool isPublished;
  final bool notifyOnPublish;

  /// `draft`, `scheduled`, `live` or `expired`.
  final String status;
  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final DateTime? notifiedAt;
  final int readCount;
  final int audienceSize;

  const StaffAnnouncement({
    required this.id,
    required this.title,
    this.summary = '',
    this.content = '',
    this.coverImage,
    this.category = 'general',
    this.audience = 'all',
    this.priority = 'normal',
    this.isPinned = false,
    this.isPublished = false,
    this.notifyOnPublish = false,
    this.status = 'draft',
    this.publishedAt,
    this.expiresAt,
    this.notifiedAt,
    this.readCount = 0,
    this.audienceSize = 0,
  });

  String get text => plainText(content);

  /// Publishing it now would send members a notification.
  bool get willNotify => notifyOnPublish && notifiedAt == null;

  factory StaffAnnouncement.fromJson(Map<String, dynamic> json) {
    final cover = asString(json['cover_image']);
    return StaffAnnouncement(
      id: asInt(json['id']),
      title: asString(json['title']),
      summary: asString(json['summary']),
      content: asString(json['content']),
      coverImage: cover.isEmpty ? null : cover,
      category: asString(json['category'], 'general'),
      audience: asString(json['audience'], 'all'),
      priority: asString(json['priority'], 'normal'),
      isPinned: asBool(json['is_pinned']),
      isPublished: asBool(json['is_published']),
      notifyOnPublish: asBool(json['notify_on_publish']),
      status: asString(json['status'], 'draft'),
      publishedAt: asDate(json['published_at']),
      expiresAt: asDate(json['expires_at']),
      notifiedAt: asDate(json['notified_at']),
      readCount: asInt(json['read_count']),
      audienceSize: asInt(json['audience_size']),
    );
  }
}

class StaffFaq {
  final int id;
  final String question;

  /// HTML, as the website writes it.
  final String answer;
  final String category;
  final String audience;
  final int sortOrder;
  final bool isFeatured;
  final bool isPublished;

  const StaffFaq({
    required this.id,
    required this.question,
    this.answer = '',
    this.category = 'general',
    this.audience = 'all',
    this.sortOrder = 0,
    this.isFeatured = false,
    this.isPublished = true,
  });

  String get text => plainText(answer);

  factory StaffFaq.fromJson(Map<String, dynamic> json) => StaffFaq(
        id: asInt(json['id']),
        question: asString(json['question']),
        answer: asString(json['answer']),
        category: asString(json['category'], 'general'),
        audience: asString(json['audience'], 'all'),
        sortOrder: asInt(json['sort_order']),
        isFeatured: asBool(json['is_featured']),
        isPublished: asBool(json['is_published']),
      );
}

/// Turns typed text into the HTML the website displays.
String textToHtml(String text) {
  final escaped = text
      .trim()
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  if (escaped.isEmpty) return '';
  return escaped
      .split(RegExp(r'\n\s*\n'))
      .map((paragraph) => '<p>${paragraph.replaceAll('\n', '<br>')}</p>')
      .join();
}
