import '../api/api_client.dart';
import '../models/points.dart';
import '../utils/json_parse.dart';

/// Rollin Points balance, history and redemptions.
class PointsService {
  final ApiClient _api;

  PointsService(this._api);

  Future<PointsBalance> getBalance() async => PointsBalance.fromJson(
      asMap(unwrapData(await _api.get('/api/points/balance/'))));

  Future<PointsInfo> getInfo() async => PointsInfo.fromJson(
      asMap(unwrapData(await _api.get('/api/points/info/'))));

  Future<PointsLedgerPage> getLedger({int limit = 10, int offset = 0}) async =>
      PointsLedgerPage.fromJson(asMap(unwrapData(await _api
          .get('/api/points/ledger/?limit=$limit&offset=$offset'))));

  Future<List<PointsRedemption>> getRedemptions() async => asList(
      unwrapData(await _api.get('/api/points/redemptions/')),
      PointsRedemption.fromJson);

  Future<PointsRedemption> requestRedemption({
    required int pointsAmount,
    String rewardDescription = '',
    String note = '',
  }) async =>
      PointsRedemption.fromJson(asMap(unwrapData(await _api.post(
        '/api/points/redeem/',
        body: {
          'points_amount': pointsAmount,
          'reward_description': rewardDescription,
          'note': note,
        },
      ))));
}
