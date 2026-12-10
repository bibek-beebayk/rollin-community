import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import 'game_widgets.dart';

const _glyphs = {
  'coin': '🪙',
  'gem': '💎',
  'cards': '🃏',
  'bell': '🔔',
  'crown': '👑',
  'seven': '7️⃣',
};

class SlotsScreen extends StatefulWidget {
  final ApiClient api;

  const SlotsScreen({super.key, required this.api});

  @override
  State<SlotsScreen> createState() => _SlotsScreenState();
}

class _SlotsScreenState extends State<SlotsScreen> with GameBalance {
  @override
  ApiClient get api => widget.api;

  final _random = math.Random();
  Map<String, dynamic>? _config;
  List<Map<String, dynamic>> _history = [];

  /// `_grid[reel][row]`, row 0 at the top.
  List<List<String>> _grid = const [
    ['coin', 'gem', 'bell'],
    ['seven', 'seven', 'seven'],
    ['cards', 'crown', 'coin'],
  ];

  /// Reels that have come to rest during the current spin.
  int _stopped = 3;
  Set<String> _winningCells = {};
  String? _result;
  int _wager = 1;
  bool _busy = false;
  int _autoLeft = 0;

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
    _autoLeft = 0;
    super.dispose();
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
    setState(() {
      _busy = true;
      error = null;
      _result = null;
      _winningCells = {};
    });
    GameSounds.play(GameSound.start);

    final Map<String, dynamic> round;
    try {
      round = await postData('/api/slots/play/',
          {'wager': _wager, 'client_request_id': newRequestId('slots')});
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _autoLeft = 0;
        });
      }
      showError(e);
      return;
    }
    if (!mounted) return;
    await _animate([
      for (final reel in (round['grid'] as List? ?? []))
        [for (final symbol in reel as List) symbol.toString()]
    ]);
    if (!mounted) return;
    _reveal(round);

    if (_autoLeft > 0) {
      setState(() => _autoLeft--);
      if (_autoLeft > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1100));
        if (mounted && _autoLeft > 0) _spin();
      }
    }
  }

  /// Shuffles the reels, stopping them left to right on the server's result.
  Future<void> _animate(List<List<String>> result) async {
    if (result.length != 3) return;
    final symbols = _glyphs.keys.toList();
    setState(() => _stopped = 0);
    for (var frame = 1; frame <= 18; frame++) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted) return;
      final stopped = frame >= 18
          ? 3
          : frame >= 14
              ? 2
              : frame >= 10
                  ? 1
                  : 0;
      if (stopped > _stopped) GameSounds.play(GameSound.stop);
      setState(() {
        _stopped = stopped;
        _grid = [
          for (var reel = 0; reel < 3; reel++)
            reel < stopped
                ? result[reel]
                : List.generate(
                    3, (_) => symbols[_random.nextInt(symbols.length)])
        ];
      });
    }
  }

  void _reveal(Map<String, dynamic> round) {
    final multiplier = asDouble(round['total_multiplier']);
    final paylines = _paylines;
    final cells = <String>{};
    for (final line in asList(round['winning_lines'], (m) => m)) {
      final index = asInt(line['line_index']);
      if (index < paylines.length) {
        for (var reel = 0; reel < paylines[index].length; reel++) {
          cells.add('$reel-${paylines[index][reel]}');
        }
      }
    }
    GameSounds.play(multiplier <= 0
        ? GameSound.lose
        : multiplier >= 15
            ? GameSound.bigWin
            : GameSound.win);
    setState(() {
      _busy = false;
      _winningCells = cells;
      _result = multiplier > 0
          ? '${multiplier >= 15 ? 'Big win!' : 'You won'} ${formatPoints(asDouble(round['payout']))} RP'
          : 'No win this time';
    });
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

  Widget _reel(int reel) => Expanded(
        child: Column(
          children: [
            for (var row = 0; row < 3; row++)
              Container(
                height: 84,
                margin: const EdgeInsets.all(4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _winningCells.contains('$reel-$row')
                      ? AppTheme.accent.withValues(alpha: 0.3)
                      : AppTheme.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    width: 2,
                    color: _winningCells.contains('$reel-$row')
                        ? AppTheme.accent
                        : Colors.transparent,
                  ),
                ),
                child: Opacity(
                  opacity: reel < _stopped ? 1 : 0.5,
                  child: Text(_glyphs[_grid[reel][row]] ?? '?',
                      style: const TextStyle(fontSize: 40)),
                ),
              ),
          ],
        ),
      );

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
                Text(_glyphs[entry.key] ?? '?',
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
                                ? AppTheme.accent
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
    return GameScaffold(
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
        Panel(
          padding: const EdgeInsets.all(8),
          child: Row(children: [_reel(0), _reel(1), _reel(2)]),
        ),
        SizedBox(
          height: 28,
          child: Text(_result ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.accent)),
        ),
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
        PlayButton(
          label: _busy ? 'Spinning…' : 'SPIN',
          onPressed: ready && !locked ? _spin : null,
        ),
        TextButton(
          onPressed:
              ready && (_autoLeft > 0 || !_busy) ? _toggleAutoplay : null,
          child: Text(_autoLeft > 0 ? 'Stop autoplay ($_autoLeft)' : 'Autoplay'),
        ),
        if (_history.isNotEmpty) ...[
          const SectionTitle('Recent spins'),
          for (final round in _history.take(10)) _historyRow(round),
        ],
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
                    color: AppTheme.textSecondary, fontSize: 12)),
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
