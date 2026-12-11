import '../utils/json_parse.dart';
import 'social.dart' show plainText;

class Announcement {
  final int id;
  final String title;
  final String summary;
  final String body;
  final String? coverImage;
  final String category;
  final String categoryLabel;
  final bool isPinned;
  bool isRead;
  final DateTime? publishedAt;

  Announcement({
    required this.id,
    required this.title,
    required this.summary,
    required this.body,
    required this.coverImage,
    required this.category,
    required this.categoryLabel,
    required this.isPinned,
    required this.isRead,
    required this.publishedAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) {
    final cover = asString(json['cover_image']);
    return Announcement(
      id: asInt(json['id']),
      title: asString(json['title']),
      summary: asString(json['summary']),
      body: plainText(asString(json['content'])),
      coverImage: cover.isEmpty ? null : cover,
      category: asString(json['category']),
      categoryLabel: asString(json['category_label']),
      isPinned: asBool(json['is_pinned']),
      isRead: asBool(json['is_read']),
      publishedAt: asDate(json['published_at'] ?? json['created_at']),
    );
  }
}

class Faq {
  final int id;
  final String question;
  final String answer;
  final String category;
  final String categoryLabel;
  final bool isFeatured;

  const Faq({
    required this.id,
    required this.question,
    required this.answer,
    required this.category,
    required this.categoryLabel,
    required this.isFeatured,
  });

  factory Faq.fromJson(Map<String, dynamic> json) => Faq(
        id: asInt(json['id']),
        question: asString(json['question']),
        answer: plainText(asString(json['answer'])),
        category: asString(json['category']),
        categoryLabel: asString(json['category_label']),
        isFeatured: asBool(json['is_featured']),
      );
}
