import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/widgets/station_heartbeat.dart';

class CountingApi extends ApiClient {
  final List<String> posts = [];
  bool fail = false;

  @override
  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    posts.add(endpoint);
    if (fail) throw Exception('offline');
    return null;
  }
}

void main() {
  testWidgets('keeps stations held while the app is open', (tester) async {
    final api = CountingApi();
    var resumed = 0;
    await tester.pumpWidget(StationHeartbeat(
        api: api, onResume: () => resumed++, child: const SizedBox()));
    expect(api.posts, ['/api/support-rooms/heartbeat/']);

    await tester.pump(StationHeartbeat.interval);
    expect(api.posts, hasLength(2));

    // A failed beat doesn't stop later ones.
    api.fail = true;
    await tester.pump(StationHeartbeat.interval);
    api.fail = false;
    await tester.pump(StationHeartbeat.interval);
    expect(api.posts, hasLength(4));

    // Nothing is sent in the background; coming back sends one at once.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(StationHeartbeat.interval * 3);
    expect(api.posts, hasLength(4));

    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(api.posts, hasLength(5));
    expect(resumed, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(StationHeartbeat.interval);
    expect(api.posts, hasLength(5));
  });
}
