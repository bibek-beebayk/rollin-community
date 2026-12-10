import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:staff_chat/api/api_client.dart';
import 'package:staff_chat/models/games.dart';
import 'package:staff_chat/screens/games/hilo_screen.dart';
import 'package:staff_chat/screens/games/plinko_board.dart';
import 'package:staff_chat/screens/games/plinko_screen.dart';
import 'package:staff_chat/screens/games/rocket_screen.dart';
import 'package:staff_chat/screens/games/slots_screen.dart';
import 'package:staff_chat/screens/games_screen.dart';
import 'package:staff_chat/utils/game_sounds.dart';

/// Returns canned responses and records writes; never touches the network.
class FakeApi extends ApiClient {
  final Map<String, dynamic> responses;
  final Map<String, dynamic> posted = {};

  FakeApi(this.responses);

  dynamic _reply(String endpoint) {
    if (!responses.containsKey(endpoint)) {
      throw Exception('unexpected $endpoint');
    }
    return {'status': 'success', 'data': responses[endpoint]};
  }

  @override
  Future<dynamic> get(String endpoint, {bool skipAuth = false}) async =>
      _reply(endpoint);

  @override
  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) async {
    posted[endpoint] = body;
    return _reply(endpoint);
  }
}

const balance = {'balance': '500.00'};

void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(500, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> open(WidgetTester tester, Widget screen) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GameSounds.available = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the plinko ball always lands in the slot the server chose', () {
    final random = math.Random(1);
    for (var slot = 0; slot <= 8; slot++) {
      final classic = plinkoPath(rows: 8, slot: slot, random: random);
      expect(classic.length, 9);
      expect(classic.last, closeTo(slot - 4, 1e-9));
      for (final drop in [-1.0, 0.0, 0.7]) {
        final free =
            freeDropPath(rows: 8, slot: slot, drop: drop, random: random);
        expect(free.length, 9);
        expect(free.first, closeTo(drop * freeDropReach, 1e-9));
        expect(free.last, closeTo(slot - 4, 1e-9));
      }
    }
  });

  test('sounds are valid WAV files', () {
    final wav = buildWav([440, 660], 0.1);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(wav.length, 44 + 2205 * 2 * 2);
  });

  test('only web download links are opened', () {
    Uri? uri(String url) =>
        PaidGame(slug: 'x', name: 'X', downloadUrl: url).safeDownloadUri;
    expect(uri('https://x.test/a.apk'), isNotNull);
    expect(uri('javascript:alert(1)'), isNull);
    expect(uri(''), isNull);
  });

  testWidgets('lobby lists games, filters them and shows paid games',
      (tester) async {
    await open(
      tester,
      GamesView(
        api: FakeApi({
          '/api/games/stats/?range=week': {'rounds_played': 7, 'total_wins': 3},
          '/api/plinko/history/': [],
          '/api/slots/history/': [
            {'created_at': '2026-03-02T00:00:00Z'}
          ],
          '/api/rocket/history/': [],
          '/api/hilo/history/': [],
          '/api/games/': [
            {'slug': 'plinko', 'name': 'Plinko'},
            {'slug': 'rocket', 'name': 'Rollin Rocket'},
          ],
          '/api/games/plinko/recent-wins/': [
            {'username': 'sam', 'multiplier': '5.57'}
          ],
          '/api/games/rocket/recent-wins/': [],
          '/api/games/paid/': [
            {'slug': 'p', 'name': 'Gold Quest', 'download_url': ''}
          ],
        }),
      ),
    );

    expect(find.text('Plinko'), findsOneWidget);
    expect(find.text('Rollin Rocket'), findsOneWidget);
    expect(find.text('Rollin 3x3'), findsOneWidget);
    expect(find.text('Last win · sam · 5.57x'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'New'));
    await tester.pumpAndSettle();
    expect(find.text('Plinko'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Favorites'));
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet.'), findsOneWidget);

    await tester.tap(find.text('Gold Quest'));
    await tester.pumpAndSettle();
    expect(find.text('Download coming soon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('slots spins and shows the server result', (tester) async {
    final api = FakeApi({
      '/api/points/balance/': balance,
      '/api/slots/config/': {
        'wager_presets': [1, 5],
        'paylines': [
          [1, 1, 1]
        ],
      },
      '/api/slots/history/': [],
      '/api/slots/play/': {
        'grid': [
          ['gem', 'seven', 'coin'],
          ['gem', 'seven', 'coin'],
          ['gem', 'seven', 'coin'],
        ],
        'winning_lines': [
          {'line_index': 0}
        ],
        'total_multiplier': '75',
        'payout': '75.00',
        'balance': '574.00',
      },
    });
    await open(tester, SlotsScreen(api: api));

    await tester.tap(find.text('SPIN'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    await tester.pumpAndSettle();

    expect(api.posted['/api/slots/play/']['wager'], 1);
    expect(find.text('Big win! 75 RP'), findsOneWidget);
    expect(find.text('⭐ 574 RP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hi-lo resumes a round, predicts and cashes out',
      (tester) async {
    Map<String, dynamic> round(String status, int steps) => {
          'status': status,
          'steps_taken': steps,
          'current_card': {'rank': '9', 'suit': 'spades'},
          'multiplier': '1.66',
          'streak': steps,
          'can_cash_out': steps > 0,
          'potential_payout': '16.60',
          'payout_amount': '16.60',
          'balance_after': '506.60',
          'odds': {
            'higher': {
              'available': true,
              'probability': '0.3846',
              'multiplier': '2.00'
            },
            'lower': {
              'available': true,
              'probability': '0.5385',
              'multiplier': '1.50'
            },
          },
        };
    final api = FakeApi({
      '/api/points/balance/': balance,
      '/api/hilo/config/': {},
      '/api/hilo/current/': round('active', 0),
      '/api/hilo/history/': [],
      '/api/hilo/predict/': {
        'step': {
          'outcome': 'win',
          'to_card': {'rank': 'K', 'suit': 'hearts'}
        },
        'round': round('active', 1),
      },
      '/api/hilo/cashout/': round('cashed_out', 1),
    });
    await open(tester, HiLoScreen(api: api));

    expect(find.text('9♠'), findsOneWidget);
    await tester.tap(find.text('Higher'));
    await tester.pumpAndSettle();
    expect(api.posted['/api/hilo/predict/'],
        {'prediction': 'higher', 'step_index': 0});
    expect(find.text('K♥'), findsOneWidget);
    expect(find.text('Correct!'), findsOneWidget);

    await tester.tap(find.text('Cash out 16.6 RP'));
    await tester.pumpAndSettle();
    expect(find.text('Cashed out 16.6 RP'), findsOneWidget);
    expect(find.text('⭐ 506.6 RP'), findsOneWidget);
  });

  testWidgets('rocket launches and cashes out', (tester) async {
    final flying = {
      'round_id': 1,
      'status': 'active',
      'wager_amount': '10.00',
      'elapsed_seconds': '2.0',
      'seconds_remaining': null,
    };
    final api = FakeApi({
      '/api/points/balance/': balance,
      '/api/rocket/config/': {},
      '/api/rocket/current/': null,
      '/api/rocket/history/': [],
      '/api/rocket/play/': flying,
      '/api/rocket/cashout/': {
        'round_id': 1,
        'status': 'cashed_out',
        'multiplier': '1.45',
        'payout_amount': '14.50',
        'balance_after': '504.50',
      },
    });
    await open(tester, RocketScreen(api: api));

    await tester.tap(find.text('Launch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    api.responses['/api/rocket/current/'] = flying;
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('In flight - cash out any time'), findsOneWidget);

    await tester.tap(find.textContaining('Cash out '));
    await tester.pumpAndSettle();
    expect(find.text('1.45x'), findsOneWidget);
    expect(find.text('Cashed out 14.5 RP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plinko drops a ball in both modes', (tester) async {
    final config = {
      'rows_options': [8],
      'risk_options': ['low', 'high'],
      'wager_options': [5, 10],
      'multipliers': {
        '8': {
          'low': [5.57, 2.09, 1.1, 0.99, 0.5, 0.99, 1.1, 2.09, 5.57]
        }
      },
    };
    final round = {
      'rows': 8,
      'slot_index': 1,
      'multiplier': '2.09',
      'payout_amount': '10.45',
      'balance_after': '505.45',
    };
    final api = FakeApi({
      '/api/points/balance/': balance,
      '/api/plinko/config/': config,
      '/api/plinko/free-drop/config/': config,
      '/api/plinko/history/': [],
      '/api/plinko/play/': round,
      '/api/plinko/free-drop/play/': round,
    });
    await open(tester, PlinkoScreen(api: api));

    await tester.tap(find.text('Drop'));
    await tester.pumpAndSettle();
    expect(find.text('2.09x · 10.45 RP'), findsOneWidget);

    await tester.tap(find.text('Free Drop'));
    await tester.pumpAndSettle();
    // Dragging past the right edge aims as far right as the rail goes.
    final board = find.byKey(const ValueKey('plinko-board'));
    await tester.drag(board, const Offset(400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drop'));
    await tester.pumpAndSettle();
    expect(api.posted['/api/plinko/free-drop/play/']['drop_position'], 1);
    expect(tester.takeException(), isNull);
  });
}
