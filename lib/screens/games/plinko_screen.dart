import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../api/api_client.dart';
import '../../models/games.dart' show formatMultiplier;
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import 'game_widgets.dart';
import 'plinko_board.dart';
import 'slots_machine.dart' show CoinBurst;

/// The most balls that can be on the board at once.
const _maxBalls = 5;

class PlinkoScreen extends StatefulWidget {
  final ApiClient api;

  const PlinkoScreen({super.key, required this.api});

  @override
  State<PlinkoScreen> createState() => _PlinkoScreenState();
}

class _PlinkoScreenState extends State<PlinkoScreen>
    with GameBalance, SingleTickerProviderStateMixin {
  @override
  ApiClient get api => widget.api;

  final _scene = PlinkoScene();

  /// Repaints the board on every frame without rebuilding the screen.
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_tick);
  double _tickerStart = 0;

  /// What to do when each ball arrives.
  final _arrivals = <PlinkoBall, VoidCallback>{};
  double? _lastPegSound;

  /// When the latest big win landed.
  double? _burst;

  /// The server's balance after the newest round, shown once all have landed.
  dynamic _serverBalance;
  int _serverRound = -1;

  /// Latest multipliers, newest first.
  final _recent = <double>[];

  bool _freeDrop = false;

  /// Config per mode, keyed by [_freeDrop].
  final Map<bool, Map<String, dynamic>> _configs = {};
  String _risk = 'low';
  int _wager = 5;
  double _drop = 0;
  String? _result;
  List<Map<String, dynamic>> _history = [];
  int _autoLeft = 0;
  int _autoRounds = 0;
  double _autoWagered = 0;
  double _autoWon = 0;

  @override
  void initState() {
    super.initState();
    GameSounds.load();
    loadBalance();
    _loadConfig();
    _loadHistory();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _config => _configs[_freeDrop];

  String get _base => _freeDrop ? '/api/plinko/free-drop' : '/api/plinko';

  Future<void> _loadConfig() async {
    final mode = _freeDrop;
    setState(() => error = null);
    try {
      final config = asMap(await getData('$_base/config/'));
      if (!mounted) return;
      setState(() {
        _configs[mode] = config;
        final wagers = _wagers;
        if (wagers.isNotEmpty && !wagers.contains(_wager)) {
          _wager = wagers.first;
        }
      });
    } catch (e) {
      showError(e);
    }
  }

  Future<void> _loadHistory() async {
    try {
      final history = asList(await getData('/api/plinko/history/'), (m) => m);
      if (mounted) setState(() => _history = history);
    } catch (e) {
      debugPrint('Plinko history unavailable: $e');
    }
  }

  int get _rows {
    final options = _config?['rows_options'] as List?;
    return options == null || options.isEmpty ? 8 : asInt(options.first, 8);
  }

  List<int> get _wagers =>
      [for (final w in (_config?['wager_options'] as List? ?? [])) asInt(w)];

  List<String> get _risks =>
      [for (final r in (_config?['risk_options'] as List? ?? [])) r.toString()];

  List<double> get _multipliers => [
        for (final m in (asMap(asMap(_config?['multipliers'])['$_rows'])[_risk]
                as List? ??
            []))
          asDouble(m)
      ];

  /// Balls falling, and balls still being asked for.
  int get _inPlay => _scene.balls.length + _scene.waiting;

  void _clearBoard() {
    _scene.clear();
    _arrivals.clear();
    _burst = null;
    _result = null;
    _frame.value++;
  }

  void _animate() {
    if (_ticker.isActive) return;
    _tickerStart = _scene.clock;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    _scene.clock = _tickerStart + elapsed.inMicroseconds / 1e6;
    final clock = _scene.clock;
    final arrived = <PlinkoBall>[];
    for (final ball in _scene.balls) {
      final touched = ball.stage(clock).floor().clamp(0, ball.path.length - 1);
      while (ball.touched < touched) {
        final row = ball.touched++;
        _scene.pegHits[(
          row,
          pegUnder(ball.path[row], row, freeDrop: _freeDrop)
        )] = clock;
        // Spaced out, so several balls don't turn into a buzz.
        if (_lastPegSound == null || clock - _lastPegSound! > 0.07) {
          _lastPegSound = clock;
          GameSounds.play(GameSound.peg);
        }
      }
      if (ball.arrived(clock)) arrived.add(ball);
    }
    for (final ball in arrived) {
      _scene.balls.remove(ball);
      _arrivals.remove(ball)?.call();
    }
    _scene.tidy();
    final bursting = _burst != null && clock - _burst! < CoinBurst.seconds;
    if (_burst != null && !bursting) setState(() => _burst = null);
    _frame.value++;
    if (_scene.still && !bursting) _ticker.stop();
  }

  /// Drops one ball. Completes when it has landed, or couldn't be played.
  Future<void> _dropBall() async {
    if (_config == null || _inPlay >= _maxBalls) return;
    if (!canAfford(_wager)) {
      _endAutoplay();
      setState(() => error = 'You do not have enough points for this wager.');
      return;
    }
    final wager = _wager;
    final drop = _drop;
    final freeDrop = _freeDrop;
    // The ball and the spent wager show at once, before the server answers.
    setState(() {
      error = null;
      _scene.waiting++;
      if (balance != null) balance = balance! - wager;
    });
    _animate();
    GameSounds.play(GameSound.start);
    HapticFeedback.selectionClick();

    final Map<String, dynamic> round;
    try {
      round = await postData('$_base/play/', {
        'rows': _rows,
        'risk_level': _risk,
        'wager_amount': wager,
        if (freeDrop) 'drop_position': double.parse(drop.toStringAsFixed(6)),
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scene.waiting--;
        if (balance != null) balance = balance! + wager;
      });
      _endAutoplay();
      showError(e);
      return;
    }
    if (!mounted) return;

    // Answers can overtake each other; keep the newest round's balance.
    final id = asInt(round['id']);
    if (id >= _serverRound) {
      _serverRound = id;
      _serverBalance = round['balance_after'];
    }
    final rows = asInt(round['rows'], _rows);
    final slot = asInt(round['slot_index']);
    final ball = PlinkoBall(
        freeDrop
            ? freeDropPath(rows: rows, slot: slot, drop: drop)
            : plinkoPath(rows: rows, slot: slot),
        _scene.clock);
    final landed = Completer<void>();
    _arrivals[ball] = () {
      _land(round, wager);
      landed.complete();
    };
    setState(() {
      _scene.waiting--;
      _scene.balls.add(ball);
    });
    _animate();
    await landed.future;
  }

  void _land(Map<String, dynamic> round, int wager) {
    final multiplier = asDouble(round['multiplier']);
    final payout = asDouble(round['payout_amount']);
    final won = multiplier >= 1;
    final big = multiplier >= 5;
    _scene.land(asInt(round['slot_index']), '+${formatPoints(payout)}',
        won: won);
    if (big) _burst = _scene.clock;
    GameSounds.play(big
        ? GameSound.bigWin
        : won
            ? GameSound.win
            : GameSound.lose);
    big ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();

    setState(() {
      _recent.insert(0, multiplier);
      if (_recent.length > 8) _recent.removeLast();
      _result = '${formatMultiplier(multiplier)} · ${formatPoints(payout)} RP';
      if (balance != null) balance = balance! + payout;
    });
    if (_autoLeft > 0) {
      _autoRounds++;
      _autoWagered += wager;
      _autoWon += payout;
    }
    if (_inPlay == 0) {
      applyBalance(_serverBalance);
      // Not before, or the list would give away balls still falling.
      _loadHistory();
    }
  }

  /// Stops autoplay and sums up the rounds it ran.
  void _endAutoplay() {
    if (!mounted) return;
    setState(() {
      _autoLeft = 0;
      if (_autoRounds > 0) {
        _result =
            '$_autoRounds rounds: played ${formatPoints(_autoWagered)}, won ${formatPoints(_autoWon)} RP';
      }
      _autoRounds = 0;
      _autoWagered = 0;
      _autoWon = 0;
    });
  }

  Future<void> _toggleAutoplay() async {
    if (_autoLeft > 0) {
      _endAutoplay();
      return;
    }
    final count = await pickAutoplayRounds(context);
    if (count == null || !mounted) return;
    setState(() => _autoLeft = count);
    while (mounted && _autoLeft > 0) {
      await _dropBall();
      if (!mounted || _autoLeft == 0) return;
      if (_autoLeft == 1) {
        _endAutoplay();
        return;
      }
      setState(() => _autoLeft--);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _config != null;
    final autoplaying = _autoLeft > 0;
    // The board can't change under balls that are still falling.
    final locked = _inPlay > 0 || autoplaying;
    return GameScaffold(
      title: 'Plinko',
      balance: balance,
      rules: const [
        'Pick your wager and risk level, then drop the ball.',
        'The ball bounces through the pegs into a slot, which multiplies your wager.',
        'Higher risk pays more at the edges and less in the middle.',
        'In Free Drop you choose where the ball is released.',
        'You can have up to $_maxBalls balls falling at once.',
      ],
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Classic')),
            ButtonSegment(value: true, label: Text('Free Drop')),
          ],
          selected: {_freeDrop},
          onSelectionChanged: locked
              ? null
              : (selection) {
                  setState(() {
                    _freeDrop = selection.first;
                    _clearBoard();
                  });
                  if (_config == null) _loadConfig();
                },
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 26,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final multiplier in _recent)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: (multiplier >= 5
                            ? Colors.pinkAccent
                            : multiplier >= 1
                                ? AppTheme.accent
                                : Colors.blueGrey)
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(formatMultiplier(multiplier),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Panel(
          padding: const EdgeInsets.all(8),
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // In Free Drop, touching or dragging the board aims the ball.
                void aim(Offset at) {
                  setState(() => _drop =
                      dropPositionAt(at.dx, constraints.maxWidth, _rows));
                  _frame.value++;
                }

                final canAim = _freeDrop && !autoplaying;
                return GestureDetector(
                  key: const ValueKey('plinko-board'),
                  onTapUp: canAim ? (d) => aim(d.localPosition) : null,
                  onHorizontalDragStart:
                      canAim ? (d) => aim(d.localPosition) : null,
                  onHorizontalDragUpdate:
                      canAim ? (d) => aim(d.localPosition) : null,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: PlinkoPainter(
                        repaint: _frame,
                        scene: _scene,
                        freeDrop: _freeDrop,
                        rows: _rows,
                        multipliers: _multipliers,
                        drop: _drop,
                      ),
                      foregroundPainter: _burst == null
                          ? null
                          : _Coins(_scene, _burst!, _frame),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (_freeDrop)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text(
              'Drag across the board to choose where the ball drops.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ),
        SizedBox(
          height: 24,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_result ?? '',
                style: const TextStyle(
                    color: AppTheme.accent, fontWeight: FontWeight.bold)),
          ),
        ),
        ErrorBanner(error),
        if (!ready && error != null)
          TextButton(onPressed: _loadConfig, child: const Text('Retry')),
        ChoiceRow<String>(
          label: 'Risk',
          options: _risks,
          selected: _risk,
          text: (r) => '${r[0].toUpperCase()}${r.substring(1)}',
          onChanged: locked
              ? null
              : (r) => setState(() {
                    _risk = r;
                    _clearBoard();
                  }),
        ),
        ChoiceRow<int>(
          label: 'Wager (RP)',
          options: _wagers,
          selected: _wager,
          text: (v) => '$v',
          onChanged: autoplaying ? null : (v) => setState(() => _wager = v),
        ),
        PlayButton(
          label: _inPlay == 0 ? 'Drop' : 'Drop another ($_inPlay falling)',
          onPressed:
              ready && !autoplaying && _inPlay < _maxBalls ? _dropBall : null,
        ),
        TextButton(
          onPressed:
              ready && (autoplaying || _inPlay == 0) ? _toggleAutoplay : null,
          child:
              Text(_autoLeft > 0 ? 'Stop autoplay ($_autoLeft)' : 'Autoplay'),
        ),
        if (_history.isNotEmpty) ...[
          const SectionTitle('Recent drops'),
          for (final round in _history.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                        '${round['mode'] == 'free_drop' ? 'Free Drop' : 'Classic'} · ${asString(round['risk_level'])} · ${asInt(round['wager_amount'])} RP'),
                  ),
                  Text(
                    '${formatMultiplier(asDouble(round['multiplier']))}  ${formatPoints(asDouble(round['payout_amount']))} RP',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Coins thrown up by a big win.
class _Coins extends CustomPainter {
  final PlinkoScene scene;
  final double since;

  _Coins(this.scene, this.since, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) =>
      CoinBurst(age: scene.clock - since, count: 50).paint(canvas, size);

  @override
  bool shouldRepaint(_Coins old) => old.since != since;
}
