import '../api/api_client.dart';
import '../models/member.dart';
import '../models/staff_request.dart';
import '../utils/json_parse.dart';

/// Staff management of member accounts.
class MembersApi {
  final ApiClient api;

  const MembersApi(this.api);

  static const pageSize = 30;

  /// [filters] holds the server's query parameters, e.g. `{'login': 'never'}`.
  Future<MemberPage> list({
    Map<String, String> filters = const {},
    String search = '',
    String ordering = 'newest_joined',
    int offset = 0,
  }) async {
    final query = Uri(queryParameters: {
      ...filters,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'ordering': ordering,
      'limit': '$pageSize',
      if (offset > 0) 'offset': '$offset',
    }).query;
    return MemberPage.fromJson(
        asMap(unwrapData(await api.get('/api/auth/users/?$query'))));
  }

  String _member(int id) => '/api/auth/staff/users/$id';

  Future<List<StaffNote>> notes(int id) async => asList(
      unwrapData(await api.get('${_member(id)}/notes/')), StaffNote.fromJson);

  Future<void> addNote(int id, String body) =>
      api.post('${_member(id)}/notes/', body: {'body': body});

  /// A member's redemption requests, newest first.
  Future<({List<StaffRequest> results, int? nextOffset})> requests(int id,
      {int offset = 0}) async {
    final data = asMap(unwrapData(
        await api.get('${_member(id)}/requests/?limit=20&offset=$offset')));
    return (
      results: asList(data['results'], StaffRequest.fromJson),
      nextOffset: asIntOrNull(data['next_offset']),
    );
  }

  /// Staff actions that mention this member.
  Future<List<AuditEntry>> history(String username) async {
    final query =
        Uri(queryParameters: {'search': username, 'limit': '25'}).query;
    return asList(unwrapData(await api.get('/api/staff/activity-log/?$query')),
        AuditEntry.fromJson);
  }

  /// Signs the member out everywhere and blocks new logins.
  Future<void> deactivate(int id, String reason) =>
      api.post('${_member(id)}/deactivate/', body: {'reason': reason});

  Future<void> reactivate(int id) => api.post('${_member(id)}/reactivate/');

  Future<void> setTestUser(int id, bool value) =>
      api.patch('${_member(id)}/test-user/', body: {'is_test_user': value});
}
