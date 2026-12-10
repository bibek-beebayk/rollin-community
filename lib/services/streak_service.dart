import '../api/api_client.dart';
import '../models/streak.dart';
import '../utils/json_parse.dart';

/// Daily login streak and its rewards.
class StreakService {
  final ApiClient _api;

  StreakService(this._api);

  Future<LoginStreak> getStreak() async => LoginStreak.fromJson(
      asMap(unwrapData(await _api.get('/api/rewards/streak/'))));

  /// Counts today towards the streak.
  Future<LoginStreak> recordVisit() async => LoginStreak.fromJson(asMap(
      unwrapData(await _api.post('/api/rewards/streak/visit/', body: {}))));

  Future<List<StreakRedemption>> getRedemptions() async => asList(
      unwrapData(await _api.get('/api/rewards/streak/redemptions/')),
      StreakRedemption.fromJson);

  Future<StreakRedemption> requestRedemption({
    required String hiRollinUsername,
    String note = '',
  }) async =>
      StreakRedemption.fromJson(asMap(unwrapData(await _api.post(
        '/api/rewards/streak/redeem/',
        body: {'hi_rollin_username': hiRollinUsername, 'note': note},
      ))));
}
