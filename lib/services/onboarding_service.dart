import '../api/api_client.dart';
import '../utils/json_parse.dart';

class SuggestedPlayer {
  final int id;
  final String username;
  final String headline;
  final String? avatarUrl;

  const SuggestedPlayer({
    required this.id,
    required this.username,
    required this.headline,
    this.avatarUrl,
  });

  factory SuggestedPlayer.fromJson(Map<String, dynamic> json) =>
      SuggestedPlayer(
        id: asInt(json['id']),
        username: asString(json['username']),
        headline: asString(json['headline'], 'Player'),
        avatarUrl: json['avatar']?.toString(),
      );
}

/// First-run social onboarding.
class OnboardingService {
  final ApiClient _api;

  OnboardingService(this._api);

  Future<bool> isCompleted() async {
    final data =
        asMap(unwrapData(await _api.get('/api/social/onboarding/state/')));
    return asBool(data['has_completed_social_onboarding']);
  }

  Future<void> markSuggestionsSeen() => _api.patch(
        '/api/social/onboarding/state/',
        body: {'has_seen_player_suggestions': true},
      );

  Future<void> complete() => _api.patch(
        '/api/social/onboarding/state/',
        body: {'has_completed_social_onboarding': true},
      );

  Future<List<SuggestedPlayer>> getSuggestedPlayers() async => asList(
      unwrapData(await _api.get('/api/social/suggestions/players/')),
      SuggestedPlayer.fromJson);

  Future<void> sendConnectionRequest(int userId) => _api.post(
        '/api/social/connections/create/',
        body: {'target_user_id': userId, 'initiated_from_onboarding': true},
      );
}
