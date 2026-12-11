import '../api/api_client.dart';
import '../models/staff_request.dart';
import '../utils/json_parse.dart';

/// Staff review of redemption requests.
class RequestsApi {
  final ApiClient api;

  const RequestsApi(this.api);

  Future<RequestPage> list({
    String status = 'needs_action',
    String source = '',
    String search = '',
    bool newestFirst = false,
    int offset = 0,
  }) async {
    final query = Uri(queryParameters: {
      'status': status,
      if (source.isNotEmpty) 'source': source,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'ordering': newestFirst ? 'newest' : 'oldest',
      'limit': '20',
      if (offset > 0) 'offset': '$offset',
    }).query;
    return RequestPage.fromJson(
        asMap(unwrapData(await api.get('/api/rewards/requests/?$query'))));
  }

  /// [status] is `approved`, `completed` or `rejected`.
  Future<void> review(StaffRequest request, String status, String note) {
    final base = request.kind == 'points'
        ? '/api/points/redemptions'
        : '/api/rewards/streak/redemptions';
    return api.patch('$base/${request.id}/',
        body: {'status': status, 'staff_note': note});
  }
}
