import '../api/api_client.dart';
import '../models/content.dart';
import '../utils/json_parse.dart';

/// Staff management of posts, announcements and FAQs.
class ContentApi {
  final ApiClient api;

  const ContentApi(this.api);

  /// [tab] is `recent`, `pinned`, `hidden` or `staff`.
  Future<StaffPostPage> posts(
      {String tab = 'recent', String search = '', int offset = 0}) async {
    final query = Uri(queryParameters: {
      'tab': tab,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'limit': '25',
      if (offset > 0) 'offset': '$offset',
    }).query;
    return StaffPostPage.fromJson(
        asMap(unwrapData(await api.get('/api/posts/staff/?$query'))));
  }

  /// [action] is `hide`, `restore`, `pin`, `unpin` or `delete`. Hiding and
  /// deleting need a [reason].
  Future<void> moderate(int postId, String action, {String reason = ''}) =>
      api.post('/api/posts/$postId/staff-action/',
          body: {'action': action, 'reason': reason});

  Future<List<StaffAnnouncement>> announcements() async => asList(
      unwrapData(await api.get('/api/announcements/manage/')),
      StaffAnnouncement.fromJson);

  /// Creates, or updates [id]. Only the fields given are changed on update.
  Future<void> saveAnnouncement(
      {int? id, required Map<String, String> fields, String? coverPath}) =>
      api.sendForm(
        id == null ? 'POST' : 'PATCH',
        id == null ? '/api/announcements/' : '/api/announcements/$id/',
        fields: fields,
        fileField: 'cover_image',
        filePaths: [if (coverPath != null) coverPath],
      );

  /// [action] is `publish`, `unpublish` or `duplicate`.
  Future<void> announcementAction(int id, String action) =>
      api.post('/api/announcements/$id/$action/');

  Future<void> setAnnouncementPinned(int id, bool pinned) =>
      api.patch('/api/announcements/$id/', body: {'is_pinned': pinned});

  Future<void> deleteAnnouncement(int id) =>
      api.delete('/api/announcements/$id/');

  Future<List<StaffFaq>> faqs() async => asList(
      unwrapData(await api.get('/api/faqs/manage/')), StaffFaq.fromJson);

  Future<void> saveFaq({int? id, required Map<String, dynamic> fields}) =>
      id == null
          ? api.post('/api/faqs/', body: fields)
          : api.patch('/api/faqs/$id/', body: fields);

  Future<void> deleteFaq(int id) => api.delete('/api/faqs/$id/');
}
