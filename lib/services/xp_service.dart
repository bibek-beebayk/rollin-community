import '../api/api_client.dart';
import '../models/xp.dart';
import '../utils/json_parse.dart';

/// XP, ranks, challenges and achievements. Errors are thrown to the caller.
class XpService {
  final ApiClient _api;

  XpService(this._api);

  Future<XpStatus> getStatus() async => XpStatus.fromJson(
      asMap(unwrapData(await _api.get('/api/xp/status/'))));

  Future<List<ChallengeProgress>> getDailyProgress() async => asList(
      unwrapData(await _api.get('/api/xp/daily-progress/')),
      ChallengeProgress.fromJson);

  Future<List<Achievement>> getAchievements() async => asList(
      unwrapData(await _api.get('/api/xp/achievements/')),
      Achievement.fromJson);

  Future<List<RankTier>> getRankTiers() async {
    final data = asMap(unwrapData(await _api.get('/api/xp/rank-tiers/')));
    return asList(data['tiers'], RankTier.fromJson);
  }

  Future<XpStatus> acknowledgeLevelUp() async => XpStatus.fromJson(asMap(
      unwrapData(
          await _api.post('/api/xp/acknowledge-level-up/', body: {}))));
}
