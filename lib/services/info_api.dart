import '../api/api_client.dart';
import '../models/info.dart';
import '../utils/json_parse.dart';

/// Announcements and frequently asked questions.
class InfoApi {
  final ApiClient api;

  InfoApi(this.api);

  Future<List<Announcement>> announcements() async => asList(
      unwrapData(await api.get('/api/announcements/')), Announcement.fromJson);

  Future<Announcement> announcement(int id) async => Announcement.fromJson(
      asMap(unwrapData(await api.get('/api/announcements/$id/'))));

  Future<void> markAnnouncementRead(int id) async {
    await api.post('/api/announcements/$id/read/');
  }

  Future<List<Faq>> faqs() async =>
      asList(unwrapData(await api.get('/api/faqs/')), Faq.fromJson);
}
