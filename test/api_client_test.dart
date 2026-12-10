import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_chat/api/api_client.dart';

/// A server that only accepts `new-access` and rotates refresh tokens.
MockClient fakeServer(List<String> refreshCalls) => MockClient((request) async {
      if (request.url.path == '/api/auth/token/refresh/') {
        final sent = jsonDecode(request.body)['refresh'] as String;
        refreshCalls.add(sent);
        if (sent != 'old-refresh') return http.Response('{}', 401);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return http.Response(
            jsonEncode({
              'status': 'success',
              'data': {'access': 'new-access', 'refresh': 'new-refresh'},
            }),
            200);
      }
      return request.headers['Authorization'] == 'Bearer new-access'
          ? http.Response('{"ok": true}', 200)
          : http.Response('{"message": "expired"}', 401);
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(
      {'access_token': 'old-access', 'refresh_token': 'old-refresh'}));

  test('an expired GET refreshes, retries and saves both tokens', () async {
    final calls = <String>[];
    final api = ApiClient(httpClient: fakeServer(calls));

    expect(await api.get('/api/thing/'), {'ok': true});

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('access_token'), 'new-access');
    expect(prefs.getString('refresh_token'), 'new-refresh');
  });

  test('simultaneous requests share one refresh', () async {
    final calls = <String>[];
    final server = fakeServer(calls);
    final first = ApiClient(httpClient: server);
    final second = ApiClient(httpClient: server);

    final results = await Future.wait([
      first.get('/api/a/'),
      second.post('/api/b/', body: {}),
      first.get('/api/c/'),
    ]);

    expect(results, everyElement({'ok': true}));
    expect(calls, ['old-refresh']);
  });

  test('a rejected refresh surfaces the original error', () async {
    SharedPreferences.setMockInitialValues(
        {'access_token': 'old-access', 'refresh_token': 'revoked'});
    final api = ApiClient(httpClient: fakeServer([]));

    await expectLater(api.get('/api/thing/'),
        throwsA(predicate((e) => e.toString().contains('expired'))));
  });
}
