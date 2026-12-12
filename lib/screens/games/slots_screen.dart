import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../api/api_client.dart';
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import 'game_widgets.dart';
import 'slots_machine.dart';

class SlotsScreen extends StatefulWidget {
  final ApiClient api;

  const SlotsScreen({super.key, required this.api});

  @override
  State<SlotsScreen> createState() => _SlotsScreenState();
}

class _SlotsScreenState extends State<SlotsScreen>
    with GameBalance, SingleTickerProviderStateMixin, WidgetsBindingObserver {
  @override
  ApiClient get api => widget.api;

  final _random = math.Random();
  Map<String, dynamic>? _config;
  List<Map<String, dynamic>> _history = [];

  /// Top to bottom on each reel.
  late final List<SlotReel> _reels = [
    for (final shown in const [
      ['coin', 'gem', 'bell'],
      ['seven', 'seven', 'seven'],
      ['cards', 'crown', 'coin'],
    ])
      SlotReel(shown, _random)
  ];

  /// Redraws every frame while something is moving.
  late final Ticker _ticker = createTicker(_onFrame);
  Duration _lastFrame = Duration.zero;
  double _time = 0;

  /// Completes when the last reel stops.
  Completer<void>? _landed;
  Set<String> _teaseCells = {};
  int? _teaseReel;
  String? _teaseText;

  /// The last win: its lines, size and when it happened on the [_time] clock.
  List<Map<String, dynamic>> _wins = [];
  double _payout = 0;
  double _multiplier = 0;
  double _wonAt = -10;

  String? _result;
  int _wager = 1;
  bool _busy = false;
  int _autoLeft = 0;

  static const _celebration = 3.0;
  static const _lineNames = [
    'Middle row',
    'Top row',
    'Bottom row',
    'V shape',
    'Peak shape'
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameSounds.load();
    loadBalance();
    _loadConfig();
    _loadHistory();
  }

  @override
  void dispose() {
    _autoLeft = 0;
    WidgetsBinding.instance.removeObserver(this);
    GameSounds.stopEngine();
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) GameSounds.stopEngine();
  }

  void _animate() {
    if (_ticker.isActive) return;
    _lastFrame = Duration.zero;
    _ticker.start();
  }

  void _onFrame(Duration elapsed) {
    final dt = (elapsed - _lastFrame).inMicroseconds / 1e6;
    _lastFrame = elapsed;
    _time += dt;
    for (var i = 0; i < _reels.length; i++) {
      if (!_reels[i].tick(_time, dt)) continue;
      GameSounds.play(GameSound.stop);
      HapticFeedback.lightImpact();
    }
    if (!_reels.any((r) => r.moving)) {
      final landed = _landed;
      _landed = null;
      if (landed != null) {
        GameSounds.stopEngine();
        landed.complete();
      } else if (!_busy && _time - _wonAt >= _celebration) {
        _ticker.stop();
      }
    }
    setState(() {});
  }

  /// Stops the reels left to right on [grid], `grid[reel][row]`.
  Future<void> _land(List<List<String>> grid, {bool suspense = true}) {
    final tease = suspense ? _findTease(grid) : <String>{};
    for (var i = 0; i < 3; i++) {
      final extra = i == 2 && tease.isNotEmpty ? 1.3 : 0.0;
      _reels[i].land(grid[i], _time, 0.7 + i * 0.4 + extra);
    }
    if (tease.isNotEmpty) {
      _teaseCells = tease;
      _teaseReel = 2;
    }
    return (_landed = Completer<void>()).future;
  }

  /// The cells on the first two reels that line up for a big prize.
  Set<String> _findTease(List<List<String>> grid) {
    final table = asMap(_config?['paytable']);
    final cells = <String>{};
    String? best;
    for (final line in _paylines) {
      final symbol = grid[0][line[0]];
      if (grid[1][line[1]] != symbol || asDouble(table[symbol]) < 10) continue;
      cells.addAll(['0-${line[0]}', '1-${line[1]}']);
      if (best == null || asDouble(table[symbol]) > asDouble(table[best])) {
        best = symbol;
      }
    }
    _teaseText =
        best == null ? null : 'One more ${slotGlyphs[best]} for ${formatPoints(asDouble(table[best]))}x…';
    return cells;
  }

  Future<void> _loadConfig() async {
    setState(() => error = null);
    try {
      final config = asMap(await getData('/api/slots/config/'));
      if (!mounted) return;
      setState(() {
        _config = config;
        final presets = _presets;
        if (presets.isNotEmpty) _wager = presets.first;
      });
    } catch (e) {
      showError(e);
    }
  }

  Future<void> _loadHistory() async {
    try {
      final history =
          asList(await getData('/api/slots/history/'), (m) => m);
      if (mounted) setState(() => _history = history);
    } catch (e) {
      debugPrint('Slots history unavailable: $e');
    }
  }

  List<int> get _presets => [
        for (final p in (_config?['wager_presets'] as List? ?? [])) asInt(p)
      ];

  List<List<int>> get _paylines => [
        for (final line in (_config?['paylines'] as List? ?? []))
          [for (final row in line as List) asInt(row)]
      ];

  Future<void> _spin() async {
    if (_busy || _config == null) return;
    if (!canAfford(_wager)) {
      setState(() {
        _autoLeft = 0;
        error = 'You do not have enough Reward Points for this wager.';
      });
      return;
    }
    final before = [
      for (final reel in _reels)
        [for (var row = 0; row < 3; row++) reel.symbol(reel.offset.round() + row)]
    ];
    setState(() {
      _busy = true;
      error = null;
      _result = null;
      _wins = [];
      _wonAt = -10;
      _teaseCells = {};
      _teaseReel = null;
      _teaseText = null;
      for (final reel in _reels) {
        reel.spin();
      }
    });
    _animate();
    HapticFeedback.mediumImpact();
    GameSounds.startReels();

    final Map<String, dynamic> round;
    final List<List<String>> grid;
    try {
      round = await postData('/api/slots/play/',
          {'wager': _wager, 'client_request_id': newRequestId('slots')});
      grid = [
        for (final reel in (round['grid'] as List? ?? []))
          [for (final symbol in reel as List) symbol.toString()]
      ];
      if (grid.length != 3) throw const FormatException('No reels in result');
    } catch (e) {
      if (!mounted) return;
      _autoLeft = 0;
      await _land(before, suspense: false);
      if (mounted) setState(() => _busy = false);
      showError(e);
      return;
    }
    if (!mounted) return;
    await _land(grid);
    if (!mounted) return;
    _reveal(round);

    if (_autoLeft > 0) {
      setState(() => _autoLeft--);
      if (_autoLeft > 0) {
        await Future<void>.delayed(
            Duration(milliseconds: _wins.isEmpty ? 900 : 2200));
        if (mounted && _autoLeft > 0) _spin();
      }
    }
  }

  void _reveal(Map<String, dynamic> round) {
    final multiplier = asDouble(round['total_multiplier']);
    final big = multiplier >= 15;
    GameSounds.play(multiplier <= 0
        ? GameSound.lose
        : big
            ? GameSound.bigWin
            : GameSound.win);
    if (multiplier > 0) {
      big ? HapticFeedback.vibrate() : HapticFeedback.heavyImpact();
    }
    setState(() {
      _busy = false;
      _teaseCells = {};
      _teaseReel = null;
      _teaseText = null;
      _multiplier = multiplier;
      _payout = asDouble(round['payout']);
      if (multiplier > 0) {
        _wins = asList(round['winning_lines'], (m) => m);
        _wonAt = _time;
        _result = big ? 'Big win!' : 'You won';
      } else {
        _result = 'No win this time';
      }
    });
    _animate();
    applyBalance(round['balance']);
    _loadHistory();
  }

  Future<void> _toggleAutoplay() async {
    if (_autoLeft > 0) {
      setState(() => _autoLeft = 0);
      return;
    }
    final count = await pickAutoplayRounds(context);
    if (count == null || !mounted) return;
    setState(() => _autoLeft = count);
    _spin();
  }

  /// The words under the machine.
  Widget _banner() {
    final age = _time - _wonAt;
    String title = 'Line up three to win';
    String? detail;
    var color = PlayerColors.muted;
    var size = 18.0;

    if (_teaseText != null && _reels[2].moving && !_reels[1].moving) {
      title = _teaseText!;
      color = PlayerColors.gold;
      size = 22;
    } else if (_busy) {
      title = 'Good luck…';
    } else if (_wins.isNotEmpty) {
      // The amount counts up.
      final counted = _payout *
          Curves.easeOut.transform((age / 1.1).clamp(0.0, 1.0).toDouble());
      title = '$_result ${formatPoints(age >= 1.1 ? _payout : counted.floorToDouble())} RP';
      color = PlayerColors.gold;
      size = _multiplier >= 15 ? 32 : 26;
      final line = _wins[(age.clamp(0, 1e6) / 0.8).floor() % _wins.length];
      final index = asInt(line['line_index']);
      detail = [
        if (index < _lineNames.length) _lineNames[index],
        if (_wins.length > 1) '${_wins.length} lines',
        '${formatPoints(_multiplier)}x total',
      ].join(' · ');
    } else if (_result != null) {
      title = _result!;
    }

    return SizedBox(
      height: 68,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title,
                style: displayStyle(context, size, color: color)),
          ),
          if (detail != null)
            Text(detail,
                style: const TextStyle(
                    color: PlayerColors.muted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _paytable() {
    final labels = {
      for (final s in asList(_config?['symbols'], (m) => m))
        asString(s['id']): asString(s['label'])
    };
    final table = asMap(_config?['paytable']);
    const names = ['Middle row', 'Top row', 'Bottom row', 'V shape', 'Peak shape'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Three of a kind pays'),
        for (final entry in table.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Text(slotGlyphs[entry.key] ?? '?',
                    style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(child: Text(labels[entry.key] ?? entry.key)),
                Text('${formatPoints(asDouble(entry.value))}x',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        const SectionTitle('5 paylines'),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            for (var i = 0; i < _paylines.length; i++)
              Column(
                children: [
                  for (var row = 0; row < 3; row++)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var reel = 0; reel < 3; reel++)
                          Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsets.all(1),
                            color: _paylines[i][reel] == row
                                ? PlayerColors.gold
                                : Colors.white12,
                          ),
                      ],
                    ),
                  if (i < names.length)
                    Text(names[i], style: const TextStyle(fontSize: 11)),
                ],
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _config != null;
    final locked = _busy || _autoLeft > 0;
    final paylines = _paylines;
    final age = _time - _wonAt;
    final won = _wins.isNotEmpty;
    final table = asMap(_config?['paytable']);

    return Stack(
      children: [
        GameScaffold(
          title: 'Rollin 3x3',
          balance: balance,
          rulesTitle: 'Rollin 3x3 rules',
          rules: const [
            'Choose your wager (the total for the spin, not per line) and press Spin.',
            'A payline pays when all 3 of its positions show the same symbol.',
            'Several paylines can win on one spin, and their payouts add up.',
          ],
          rulesExtra: ready ? _paytable() : null,
          children: [
            SlotMachine(
              reels: _reels,
              time: _time,
              winningLines: [
                for (final line in _wins)
                  if (asInt(line['line_index']) < paylines.length)
                    paylines[asInt(line['line_index'])]
              ],
              teaseCells: _teaseCells,
              teaseReel: _reels[1].moving ? null : _teaseReel,
              winAge: won ? age : null,
            ),
            _banner(),
            ErrorBanner(error),
            if (!ready && error != null)
              TextButton(onPressed: _loadConfig, child: const Text('Retry')),
            ChoiceRow<int>(
              label: 'Wager (RP)',
              options: _presets,
              selected: _wager,
              text: (v) => '$v',
              onChanged: locked ? null : (v) => setState(() => _wager = v),
            ),
            GoldButton(
              _busy ? 'Spinning…' : 'SPIN',
              large: true,
              onPressed: ready && !locked ? _spin : null,
            ),
            TextButton(
              onPressed: ready && (_autoLeft > 0 || !_busy)
                  ? _toggleAutoplay
                  : null,
              child: Text(
                  _autoLeft > 0 ? 'Stop autoplay ($_autoLeft)' : 'Autoplay'),
            ),
            if (table.isNotEmpty)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 8,
                children: [
                  for (final entry in table.entries)
                    TagPill(
                      '${slotGlyphs[entry.key] ?? '?'} ${formatPoints(asDouble(entry.value))}x',
                      color: PlayerColors.raised,
                    ),
                ],
              ),
            if (_history.isNotEmpty) ...[
              const SectionTitle('Recent spins'),
              for (final round in _history.take(10)) _historyRow(round),
            ],
          ],
        ),
        if (won && age < CoinBurst.seconds)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter:
                    CoinBurst(age: age, count: _multiplier >= 15 ? 90 : 34),
              ),
            ),
          ),
      ],
    );
  }

  Widget _historyRow(Map<String, dynamic> round) {
    final net = asDouble(round['net']);
    final at = asDate(round['created_at']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text('Wager ${asInt(round['wager'])} RP')),
          if (at != null)
            Text(formatRelativeTime(at, DateTime.now()),
                style: const TextStyle(
                    color: PlayerColors.muted, fontSize: 12)),
          const SizedBox(width: 12),
          Text('${formatSignedPoints(net)} RP',
              style: TextStyle(
                  color: net > 0 ? Colors.greenAccent : Colors.white70,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
