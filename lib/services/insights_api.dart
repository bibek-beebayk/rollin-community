import 'package:intl/intl.dart';
import '../api/api_client.dart';
import '../models/insights.dart';
import '../models/member.dart';
import '../utils/json_parse.dart';

/// Analytics and the staff activity log.
class InsightsApi {
  final ApiClient api;

  const InsightsApi(this.api);

  /// Empty [userType] and [eventType] mean everything.
  Future<Traffic> traffic(
      {int days = 30, String userType = '', String eventType = ''}) async {
    final query = Uri(queryParameters: {
      'days': '$days',
      if (userType.isNotEmpty) 'user_type': userType,
      if (eventType.isNotEmpty) 'event_type': eventType,
    }).query;
    return Traffic.fromJson(
        asMap(unwrapData(await api.get('/api/analytics/dashboard/?$query'))));
  }

  Future<Business> business({int days = 30}) async => Business.fromJson(asMap(
      unwrapData(await api.get('/api/analytics/business/?days=$days'))));

  /// [group] is `redemptions`, `users`, `announcements`, `posts` or empty.
  Future<({List<AuditEntry> results, int total, int? nextOffset})> activity({
    String group = '',
    String actor = '',
    String search = '',
    DateTime? from,
    DateTime? to,
    int offset = 0,
  }) async {
    final day = DateFormat('yyyy-MM-dd');
    final query = Uri(queryParameters: {
      if (group.isNotEmpty) 'action_group': group,
      if (actor.isNotEmpty) 'actor': actor,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (from != null) 'date_from': day.format(from),
      if (to != null) 'date_to': day.format(to),
      'limit': '25',
      if (offset > 0) 'offset': '$offset',
    }).query;
    final data = asMap(
        unwrapData(await api.get('/api/staff/activity-log/?$query')));
    return (
      results: asList(data['results'], AuditEntry.fromJson),
      total: asInt(data['count']),
      nextOffset: asIntOrNull(data['next_offset']),
    );
  }

  /// Usernames of staff accounts, to filter the log by person.
  Future<List<String>> staffNames() async {
    final data = asMap(unwrapData(await api.get(
        '/api/auth/users/?user_type=staff&ordering=name_asc&limit=100')));
    return asList(data['results'], (row) => asString(row['username']));
  }
}
