import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/games.dart' show formatMultiplier;
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import 'game_widgets.dart';
import 'plinko_board.dart';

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

  late final AnimationController _flight = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200));

  bool _freeDrop = false;

  /// Config per mode, keyed by [_freeDrop].
  final Map<bool, Map<String, dynamic>> _configs = {};
  String _risk = 'low';
  int _wager = 5;
  double _drop = 0;
  List<double>? _path;
  int? _landed;
  String? _result;
  List<Map<String, dynamic>> _history = [];
  bool _busy = false;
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
    _flight.dispose();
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

  List<String> get _risks => [
        for (final r in (_config?['risk_options'] as List? ?? [])) r.toString()
      ];

  List<double> get _multipliers => [
        for (final m
            in (asMap(asMap(_config?['multipliers'])['$_rows'])[_risk]
                    as List? ??
                []))
          asDouble(m)
      ];

  void _clearBoard() {
    _path = null;
    _landed = null;
    _result = null;
  }

  Future<void> _dropBall() async {
    if (_busy || _config == null) return;
    if (!canAfford(_wager)) {
      _endAutoplay();
      setState(() => error = 'You do not have enough points for this wager.');
      return;
    }
    setState(() {
      _busy = true;
      error = null;
      _clearBoard();
    });

    final Map<String, dynamic> round;
    try {
      round = await postData('$_base/play/', {
        'rows': _rows,
        'risk_level': _risk,
        'wager_amount': _wager,
        if (_freeDrop) 'drop_position': double.parse(_drop.toStringAsFixed(6)),
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _endAutoplay();
      showError(e);
      return;
    }
    if (!mounted) return;
    GameSounds.play(GameSound.start);
    final rows = asInt(round['rows'], _rows);
    final slot = asInt(round['slot_index']);
    setState(() => _path = _freeDrop
        ? freeDropPath(rows: rows, slot: slot, drop: _drop)
        : plinkoPath(rows: rows, slot: slot));
    await _flight.forward(from: 0);
    if (!mounted) return;

    final multiplier = asDouble(round['multiplier']);
    final payout = asDouble(round['payout_amount']);
    GameSounds.play(multiplier >= 5
        ? GameSound.bigWin
        : multiplier >= 1
            ? GameSound.win
            : GameSound.lose);
    setState(() {
      _busy = false;
      _landed = asInt(round['slot_index']);
      _result = '${formatMultiplier(multiplier)} · ${formatPoints(payout)} RP';
    });
    applyBalance(round['balance_after']);
    _loadHistory();

    if (_autoLeft > 0) {
      _autoRounds++;
      _autoWagered += _wager;
      _autoWon += payout;
      if (_autoLeft == 1) {
        _endAutoplay();
        return;
      }
      setState(() => _autoLeft--);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (mounted && _autoLeft > 0) _dropBall();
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
    _dropBall();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _config != null;
    final locked = _busy || _autoLeft > 0;
    return GameScaffold(
      title: 'Plinko',
      balance: balance,
      rules: const [
        'Pick your wager and risk level, then drop the ball.',
        'The ball bounces through the pegs into a slot, which multiplies your wager.',
        'Higher risk pays more at the edges and less in the middle.',
        'In Free Drop you choose where the ball is released.',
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
        Panel(
          padding: const EdgeInsets.all(8),
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // In Free Drop, touching or dragging the board aims the ball.
                void aim(Offset at) => setState(() {
                      _drop = dropPositionAt(
                          at.dx, constraints.maxWidth, _rows);
                      _clearBoard();
                    });
                final canAim = _freeDrop && !locked;
                return GestureDetector(
                  key: const ValueKey('plinko-board'),
                  onTapUp: canAim ? (d) => aim(d.localPosition) : null,
                  onHorizontalDragStart:
                      canAim ? (d) => aim(d.localPosition) : null,
                  onHorizontalDragUpdate:
                      canAim ? (d) => aim(d.localPosition) : null,
                  child: AnimatedBuilder(
                    animation: _flight,
                    builder: (context, _) => CustomPaint(
                      size: Size.infinite,
                      painter: PlinkoPainter(
                        freeDrop: _freeDrop,
                        rows: _rows,
                        multipliers: _multipliers,
                        path: _path,
                        progress: _flight.value,
                        drop: _drop,
                        landed: _landed,
                      ),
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
          onChanged: locked ? null : (v) => setState(() => _wager = v),
        ),
        PlayButton(
          label: _busy ? 'Dropping…' : 'Drop',
          onPressed: ready && !locked ? _dropBall : null,
        ),
        TextButton(
          onPressed:
              ready && (_autoLeft > 0 || !_busy) ? _toggleAutoplay : null,
          child: Text(_autoLeft > 0 ? 'Stop autoplay ($_autoLeft)' : 'Autoplay'),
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
