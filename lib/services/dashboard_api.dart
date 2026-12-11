import '../api/api_client.dart';
import '../models/dashboard.dart';
import '../utils/json_parse.dart';

/// The staff Home tab's numbers and activity.
class DashboardApi {
  final ApiClient api;

  const DashboardApi(this.api);

  Future<HomeStats> stats() async => HomeStats.fromJson(
      asMap(unwrapData(await api.get('/api/analytics/home-stats/'))));

  /// An empty [kind] means everything. The server returns at most 20.
  Future<List<ActivityItem>> activity({String kind = '', int limit = 8}) async {
    final filter = kind.isEmpty ? '' : '&kind=$kind';
    return asList(
        unwrapData(await api
            .get('/api/analytics/recent-activity/?limit=$limit$filter')),
        ActivityItem.fromJson);
  }
}
