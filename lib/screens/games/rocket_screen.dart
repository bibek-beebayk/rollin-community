import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../api/api_client.dart';
import '../../models/games.dart' show formatMultiplier;
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import 'game_widgets.dart';

/// The server's flight curve, used only to animate between polls.
double rocketMultiplier(double seconds, double growth, double accel) =>
    seconds <= 0
        ? 1
        : math.exp(math.min(growth * math.pow(seconds, accel), 20));

class RocketScreen extends StatefulWidget {
  final ApiClient api;

  const RocketScreen({super.key, required this.api});

  @override
  State<RocketScreen> createState() => _RocketScreenState();
}

class _RocketScreenState extends State<RocketScreen> with GameBalance {
  @override
  ApiClient get api => widget.api;

  static const _pollEvery = Duration(milliseconds: 500);

  final _amount = TextEditingController(text: '10');
  final _target = TextEditingController(text: '2.00');
  Map<String, dynamic>? _config;

  /// The round in flight (or counting down), if any.
  Map<String, dynamic>? _round;
  Map<String, dynamic>? _result;
  List<Map<String, dynamic>> _history = [];
  bool _auto = false;
  bool _busy = false;

  /// Time since [_round] was last received from the server.
  final _sinceSync = Stopwatch();
  Timer? _frame;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    GameSounds.load();
    loadBalance();
    _load();
    _loadHistory();
  }

  @override
  void dispose() {
    _stopFlight();
    _amount.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final config = asMap(await getData('/api/rocket/config/'));
      if (!mounted) return;
      setState(() => _config = config);
      await _resume();
    } catch (e) {
      showError(e);
    }
  }

  /// Picks up a round already running, here or on the website.
  Future<void> _resume() async {
    final current = asMap(await getData('/api/rocket/current/'));
    if (mounted && current['status'] == 'active') _fly(current);
  }

  Future<void> _loadHistory() async {
    try {
      final history = asList(await getData('/api/rocket/history/'), (m) => m);
      if (mounted) setState(() => _history = history);
    } catch (e) {
      debugPrint('Rocket history unavailable: $e');
    }
  }

  void _sync(Map<String, dynamic> round) {
    _round = round;
    _sinceSync
      ..reset()
      ..start();
  }

  void _fly(Map<String, dynamic> round) {
    _stopFlight();
    setState(() {
      _result = null;
      _sync(round);
    });
    _frame = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (mounted) setState(() {});
    });
    _schedulePoll();
  }

  void _stopFlight() {
    _frame?.cancel();
    _poll?.cancel();
    _frame = null;
    _poll = null;
    _sinceSync.stop();
  }

  void _schedulePoll() {
    _poll?.cancel();
    _poll = Timer(_pollEvery, () async {
      final id = _round?['round_id'];
      if (id == null) return;
      try {
        final latest = asMap(await getData('/api/rocket/current/'));
        // The round may have ended while this request was out.
        if (!mounted || _round?['round_id'] != id) return;
        if (latest['round_id'] != id) {
          _stopFlight();
          setState(() => _round = null);
          loadBalance();
          _loadHistory();
          return;
        }
        if (latest['status'] != 'active') {
          _resolve(latest);
          return;
        }
        _sync(latest);
      } catch (e) {
        debugPrint('Rocket poll failed: $e');
        if (!mounted || _round?['round_id'] != id) return;
      }
      _schedulePoll();
    });
  }

  void _resolve(Map<String, dynamic> round) {
    _stopFlight();
    final won = round['status'] == 'cashed_out';
    GameSounds.play(won ? GameSound.bigWin : GameSound.lose);
    HapticFeedback.mediumImpact();
    setState(() {
      _round = null;
      _result = round;
    });
    applyBalance(round['balance_after']);
    _loadHistory();
  }

  /// Seconds until launch, or 0 once flying.
  double get _countdown {
    final remaining = _round?['seconds_remaining'];
    if (remaining == null) return 0;
    return math.max(
        0, asDouble(remaining) - _sinceSync.elapsedMilliseconds / 1000);
  }

  double get _liveMultiplier {
    final round = _round;
    if (round == null) return 1;
    final since = _sinceSync.elapsedMilliseconds / 1000;
    final remaining = round['seconds_remaining'];
    final elapsed = remaining != null
        ? since - asDouble(remaining)
        : asDouble(round['elapsed_seconds']) + since;
    return rocketMultiplier(elapsed, asDouble(_config?['growth_rate'], 0.15),
        asDouble(_config?['accel_exponent'], 1.25));
  }

  Future<void> _launch() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final min = asDouble(_config?['min_wager'], 1);
    final max = asDouble(_config?['max_wager'], 1000);
    final target = double.tryParse(_target.text.trim()) ?? 0;
    String? problem;
    if (amount < min || amount > max) {
      problem = 'Enter between ${formatPoints(min)} and ${formatPoints(max)}.';
    } else if (!canAfford(amount)) {
      problem = 'You do not have enough Reward Points for this play.';
    } else if (_auto && target <= 1) {
      problem = 'Auto cash out must be greater than 1.00x.';
    }
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      error = null;
    });
    try {
      final round = await postData('/api/rocket/play/', {
        'wager_amount': amount,
        if (_auto) 'auto_cashout_multiplier': target,
        'client_request_id': newRequestId('rocket'),
      });
      GameSounds.play(GameSound.start);
      if (mounted) {
        _fly(round);
        loadBalance();
      }
    } catch (e) {
      showError(e);
      try {
        await _resume();
      } catch (_) {
        // The original error is already shown.
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cashOut() async {
    if (_busy || _round == null) return;
    setState(() {
      _busy = true;
      error = null;
    });
    try {
      final round = await postData('/api/rocket/cashout/', {});
      if (mounted) _resolve(round);
    } catch (e) {
      // Polling carries on and will report how the round ended.
      showError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _display() {
    final flying = _round != null && _countdown <= 0;
    final result = _result;
    final String headline;
    final String caption;
    var color = Colors.white;
    var height = 0.0;
    if (_round != null && !flying) {
      headline = '${_countdown.ceil()}';
      caption = 'Launching soon';
    } else if (flying) {
      final multiplier = _liveMultiplier;
      headline = formatMultiplier(multiplier);
      caption = 'In flight - cash out any time';
      color = AppTheme.accent;
      height = math.min(1, math.log(multiplier) / math.log(20));
    } else if (result != null) {
      final won = result['status'] == 'cashed_out';
      headline = formatMultiplier(asDouble(result['multiplier']));
      caption = won
          ? 'Cashed out ${formatPoints(asDouble(result['payout_amount']))} RP'
          : 'Crashed!';
      color = won ? Colors.greenAccent : Colors.redAccent;
    } else {
      headline = '1.00x';
      caption = 'Ready to launch';
    }
    final crashed = result?['status'] == 'crashed';

    return Panel(
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: 230,
        child: Stack(
          children: [
            Align(
              alignment: Alignment(-0.7 + height * 1.4, 0.85 - height * 1.6),
              child: Text(crashed ? '💥' : '🚀',
                  style: const TextStyle(fontSize: 40)),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(headline,
                      style: TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: color)),
                  Text(caption, style: TextStyle(color: color)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final round = _round;
    final flying = round != null && _countdown <= 0;
    final locked = _busy || round != null;
    final quick = [
      for (final a in (_config?['wager_quick_amounts'] as List? ?? []))
        asInt(a)
    ];
    final targets = [
      for (final t in (_config?['auto_cashout_quick_options'] as List? ?? []))
        t.toString()
    ];
    return GameScaffold(
      title: 'Rollin Rocket',
      balance: balance,
      rules: const [
        'Choose a play amount and launch. The rocket takes off after a short countdown.',
        'The multiplier climbs from 1.00x and speeds up the longer the rocket flies.',
        'Cash out any time to win your play amount × the current multiplier.',
        'If the rocket crashes before you cash out, that play is lost.',
        'Auto cash out locks in your target without you having to tap in time.',
        'The crash point is decided on the server before the round starts.',
      ],
      children: [
        _display(),
        if (_history.isNotEmpty)
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in _history)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(
                      formatMultiplier(asDouble(item['result_multiplier'])),
                      style: TextStyle(
                        color: item['status'] == 'cashed_out'
                            ? Colors.greenAccent
                            : Colors.redAccent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ErrorBanner(error),
        if (_config == null && error != null)
          TextButton(onPressed: _load, child: const Text('Retry')),
        if (round != null)
          PlayButton(
            label: flying
                ? 'Cash out ${formatPoints(asDouble(round['wager_amount']) * _liveMultiplier)} RP'
                : 'Launching…',
            color: Colors.green.shade700,
            onPressed: flying && !_busy ? _cashOut : null,
          )
        else
          PlayButton(
            label: _busy ? 'Placing…' : 'Launch',
            onPressed: _config != null && !_busy ? _launch : null,
          ),
        const SizedBox(height: 12),
        AmountInput(
          controller: _amount,
          quickAmounts: quick,
          enabled: !locked,
          onChanged: () => setState(() => error = null),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Auto cash out'),
          value: _auto,
          onChanged: locked ? null : (v) => setState(() => _auto = v),
        ),
        if (_auto) ...[
          TextField(
            controller: _target,
            enabled: !locked,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                labelText: 'Cash out at (x)', isDense: true),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final target in targets)
                ActionChip(
                  label: Text('${target}x'),
                  onPressed: locked ? null : () => _target.text = target,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
