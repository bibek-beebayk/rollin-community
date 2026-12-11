import '../api/api_client.dart';
import '../models/support.dart';
import '../utils/json_parse.dart';

/// Staff support desk calls that aren't already in ChatProvider.
class SupportApi {
  final ApiClient api;

  const SupportApi(this.api);

  Future<SupportSummary> summary() async => SupportSummary.fromJson(
      asMap(unwrapData(await api.get('/api/support-rooms/summary/'))));

  /// Joins every free station. Returns how many were joined.
  Future<int> joinAll() async {
    final data = asMap(
        unwrapData(await api.post('/api/support-rooms/join-all/')));
    final joined = data['joined'];
    return joined is List ? joined.length : 0;
  }

  Future<void> leaveAll() => api.post('/api/support-rooms/leave-all/');

  /// Only allowed while the person holding the station is inactive.
  Future<void> takeOver(int stationId) =>
      api.post('/api/support-rooms/$stationId/take-over/');

  Future<MemberDetail> member(int userId) async => MemberDetail.fromJson(
      asMap(unwrapData(await api.get('/api/auth/staff/users/$userId/'))));
}
