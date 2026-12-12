import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../api/api_client.dart';
import '../../models/games.dart' show formatMultiplier;
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import 'game_widgets.dart';
import 'rocket_scene.dart';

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

class _RocketScreenState extends State<RocketScreen>
    with GameBalance, SingleTickerProviderStateMixin, WidgetsBindingObserver {
  @override
  ApiClient get api => widget.api;

  // Counted from the previous answer, so requests never pile up.
  static const _pollEvery = Duration(milliseconds: 300);

  final _amount = TextEditingController(text: '10');
  final _target = TextEditingController(text: '2.00');
  Map<String, dynamic>? _config;

  /// The round in flight (or counting down), if any.
  Map<String, dynamic>? _round;
  Map<String, dynamic>? _result;
  List<Map<String, dynamic>> _history = [];
  bool _auto = false;
  bool _busy = false;

  /// Flight time is read off this clock as `_clock - _launchAt`. Each answer
  /// from the server is another estimate of when lift-off was; the one with
  /// the shortest round trip is the most accurate.
  final _clock = Stopwatch()..start();
  double _launchAt = 0;
  double _launchTarget = 0;
  double _bestTrip = double.infinity;
  Timer? _poll;

  /// The flight time when Cash out was pressed, while waiting for the server.
  double? _pressedAt;

  /// Ticks once per animation frame, to redraw just the moving parts.
  final _frame = ValueNotifier(0);

  /// Redraws every frame while something is moving.
  late final Ticker _ticker = createTicker(_onFrame);
  Duration _lastFrame = Duration.zero;

  /// Seconds of animation so far.
  double _time = 0;

  /// When the last round ended, on the [_time] clock.
  double _endedAt = -rocketEffectSeconds;

  /// What the sky showed when the last round ended.
  double _endSeconds = 0;

  /// The countdown number and milestone already announced.
  int _lastTick = 0;
  double _passed = 1;
  double? _milestone;
  double _milestoneAt = 0;

  static const _milestones = [1.5, 2.0, 3.0, 5.0, 10.0, 25.0, 50.0, 100.0];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameSounds.load();
    loadBalance();
    _load();
    _loadHistory();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopFlight();
    _ticker.dispose();
    _frame.dispose();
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
    final sentAt = _now;
    final current = asMap(await getData('/api/rocket/current/'));
    if (mounted && current['status'] == 'active') _fly(current, sentAt);
  }

  double get _now => _clock.elapsedMicroseconds / 1e6;

  Future<void> _loadHistory() async {
    try {
      final history = asList(await getData('/api/rocket/history/'), (m) => m);
      if (mounted) setState(() => _history = history);
    } catch (e) {
      debugPrint('Rocket history unavailable: $e');
    }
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
    _time += dt;
    _lastFrame = elapsed;
    // Ease towards a better estimate instead of jumping to it.
    _launchAt += (_launchTarget - _launchAt).clamp(-0.25 * dt, 0.25 * dt);
    if (_round == null) {
      // Let the crash or cash-out play out, then rest.
      if (_time - _endedAt >= rocketEffectSeconds) _ticker.stop();
    } else {
      _announce();
    }
    _frame.value++;
  }

  /// Sound and vibration for the countdown, lift-off and milestones.
  void _announce() {
    final countdown = _countdown;
    if (countdown > 0) {
      final tick = countdown.ceil();
      if (tick != _lastTick) {
        _lastTick = tick;
        GameSounds.play(GameSound.tick);
        HapticFeedback.selectionClick();
      }
      return;
    }
    if (_lastTick > 0) {
      _lastTick = 0;
      GameSounds.startEngine();
      HapticFeedback.heavyImpact();
    }
    final multiplier = _liveMultiplier;
    final reached = _milestones.lastWhere((m) => m <= multiplier,
        orElse: () => 1);
    if (reached > _passed) {
      _passed = reached;
      _milestone = reached;
      _milestoneAt = _time;
      GameSounds.play(GameSound.milestone);
      HapticFeedback.mediumImpact();
    }
  }

  /// Takes in an answer to a request sent at [sentAt].
  void _sync(Map<String, dynamic> round, double sentAt, {bool first = false}) {
    _round = round;
    final now = _now;
    final trip = now - sentAt;
    if (!first && trip >= _bestTrip) return;
    _bestTrip = trip;
    final remaining = round['seconds_remaining'];
    // The server worked this out about halfway through the round trip.
    _launchTarget = (sentAt + now) / 2 +
        (remaining != null
            ? asDouble(remaining)
            : -asDouble(round['elapsed_seconds']));
    if (first || (_launchTarget - _launchAt).abs() > 1) {
      _launchAt = _launchTarget;
    }
  }

  void _fly(Map<String, dynamic> round, double sentAt) {
    _stopFlight();
    setState(() {
      _result = null;
      _pressedAt = null;
      _sync(round, sentAt, first: true);
    });
    // Rejoining a flight shouldn't replay what already happened.
    _milestone = null;
    _lastTick = 0;
    _passed = _milestones.lastWhere((m) => m <= _liveMultiplier,
        orElse: () => 1);
    if (_countdown <= 0) GameSounds.startEngine();
    _animate();
    _schedulePoll();
  }

  void _stopFlight() {
    _poll?.cancel();
    _poll = null;
    GameSounds.stopEngine();
  }

  void _schedulePoll() {
    _poll?.cancel();
    _poll = Timer(_pollEvery, () async {
      final id = _round?['round_id'];
      if (id == null) return;
      try {
        final sentAt = _now;
        final latest = asMap(await getData('/api/rocket/current/'));
        // The round may have ended while this request was out, and once Cash
        // out is pressed its answer is the one that counts.
        if (!mounted || _round?['round_id'] != id || _pressedAt != null) return;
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
        _sync(latest, sentAt);
        GameSounds.revEngine(
            1 + math.min(1.0, math.log(_liveMultiplier) / math.log(20)));
      } catch (e) {
        debugPrint('Rocket poll failed: $e');
        if (!mounted || _round?['round_id'] != id) return;
      }
      _schedulePoll();
    });
  }

  /// Seconds since lift-off.
  double get _flightSeconds {
    if (_round == null) return _endSeconds;
    return math.max(0, _now - _launchAt);
  }

  void _resolve(Map<String, dynamic> round) {
    _endSeconds = _flightSeconds;
    _stopFlight();
    final won = round['status'] == 'cashed_out';
    if (won) {
      GameSounds.play(GameSound.bigWin);
      HapticFeedback.mediumImpact();
    } else {
      GameSounds.explode();
      HapticFeedback.vibrate();
    }
    _endedAt = _time;
    _milestone = null;
    _animate();
    setState(() {
      _round = null;
      _result = round;
    });
    applyBalance(round['balance_after']);
    _loadHistory();
  }

  /// Seconds until launch, or 0 once flying.
  double get _countdown =>
      _round == null ? 0 : math.max(0, _launchAt - _now);

  double get _liveMultiplier => _round == null
      ? 1
      : rocketMultiplier(
          _pressedAt ?? _flightSeconds,
          asDouble(_config?['growth_rate'], 0.15),
          asDouble(_config?['accel_exponent'], 1.25));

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
      final sentAt = _now;
      final round = await postData('/api/rocket/play/', {
        'wager_amount': amount,
        if (_auto) 'auto_cashout_multiplier': target,
        'client_request_id': newRequestId('rocket'),
      });
      GameSounds.play(GameSound.start);
      if (mounted) {
        _fly(round, sentAt);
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
    // React at once; the server is told when the press happened.
    final pressed = _flightSeconds;
    _poll?.cancel();
    HapticFeedback.heavyImpact();
    GameSounds.play(GameSound.stop);
    setState(() {
      _busy = true;
      _pressedAt = pressed;
      error = null;
    });
    try {
      final round = await postData('/api/rocket/cashout/',
          {'pressed_elapsed_seconds': pressed.toStringAsFixed(3)});
      if (mounted) _resolve(round);
    } catch (e) {
      // Polling carries on and will report how the round ended.
      showError(e);
      if (mounted && _round != null) {
        setState(() => _pressedAt = null);
        _schedulePoll();
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _display() {
    final flying = _round != null && _countdown <= 0;
    final result = _result;
    final RocketPhase phase;
    final double multiplier;
    if (_round != null) {
      phase = flying ? RocketPhase.flying : RocketPhase.countdown;
      multiplier = _liveMultiplier;
    } else if (result != null) {
      phase = result['status'] == 'cashed_out'
          ? RocketPhase.won
          : RocketPhase.crashed;
      multiplier = asDouble(result['multiplier'], 1);
    } else {
      phase = RocketPhase.idle;
      multiplier = 1;
    }
    final height = (MediaQuery.of(context).size.height * 0.46)
        .clamp(300.0, 440.0)
        .toDouble();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
            color: switch (phase) {
              RocketPhase.crashed => Colors.redAccent,
              RocketPhase.won => Colors.greenAccent,
              _ => PlayerColors.border,
            },
            width: 1.5),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: RocketScene(
                phase: phase,
                multiplier: multiplier,
                flightSeconds: _flightSeconds,
                time: _time,
                effectAge: _time - _endedAt,
                calm: MediaQuery.of(context).disableAnimations,
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 46,
            child: _readout(phase, multiplier),
          ),
          if (flying)
            Positioned(
              left: 12,
              top: 12,
              child: TagPill(flightStage(multiplier), color: Colors.black45),
            ),
          if (flying && _milestone != null && _time - _milestoneAt < 1.1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 24,
              child: Center(
                child: Transform.scale(
                  scale: Curves.elasticOut.transform(
                      ((_time - _milestoneAt) * 2).clamp(0.0, 1.0).toDouble()),
                  child: TagPill(
                      '${_milestone! == _milestone!.roundToDouble() ? _milestone!.round() : _milestone}x passed!',
                      color: PlayerColors.gold,
                      textColor: PlayerColors.onGold),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The big figure over the sky.
  Widget _readout(RocketPhase phase, double multiplier) {
    final result = _result;
    const shadow = [Shadow(blurRadius: 18, color: Colors.black87)];
    final (headline, caption, color) = switch (phase) {
      RocketPhase.countdown => (
          '${_countdown.ceil()}',
          'Get ready…',
          Colors.white
        ),
      RocketPhase.flying => (
          formatMultiplier(multiplier),
          _pressedAt == null
              ? 'In flight - cash out any time'
              : 'Cashing out…',
          Color.lerp(Colors.white, PlayerColors.gold,
              (multiplier - 1).clamp(0.0, 1.0).toDouble())!
        ),
      RocketPhase.won => (
          formatMultiplier(multiplier),
          'Cashed out ${formatPoints(asDouble(result?['payout_amount']))} RP',
          Colors.greenAccent
        ),
      RocketPhase.crashed => (
          formatMultiplier(multiplier),
          'Crashed!',
          Colors.redAccent
        ),
      RocketPhase.idle => ('1.00x', 'Ready to launch', Colors.white),
    };
    // The countdown number drops in afresh each second.
    final pop = phase == RocketPhase.countdown
        ? 1 + (_countdown.ceil() - _countdown).clamp(0.0, 1.0) * -0.35 + 0.35
        : 1.0;

    return Column(
      children: [
        Transform.scale(
          scale: pop.toDouble(),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(headline,
                style: displayStyle(context, 60, color: color)
                    .copyWith(shadows: shadow)),
          ),
        ),
        Text(caption,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                shadows: shadow)),
      ],
    );
  }

  /// Recent results, newest first.
  Widget _historyStrip() => SizedBox(
        height: 30,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final item in _history)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: TagPill(
                    formatMultiplier(asDouble(item['result_multiplier'])),
                    color: (item['status'] == 'cashed_out'
                            ? Colors.greenAccent
                            : Colors.redAccent)
                        .withValues(alpha: 0.16),
                    textColor: item['status'] == 'cashed_out'
                        ? Colors.greenAccent
                        : Colors.redAccent,
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _playButton() {
    final round = _round;
    if (round == null) {
      return SizedBox(
        width: double.infinity,
        child: GoldButton(
          _busy
              ? 'Placing…'
              : _result == null
                  ? 'Launch'
                  : 'Launch again',
          large: true,
          onPressed: _config != null && !_busy ? _launch : null,
        ),
      );
    }
    final flying = _countdown <= 0;
    // The button breathes faster and faster as there's more to lose.
    final pulse = flying
        ? 1 +
            0.018 *
                math.sin(_time * (6 + math.min(10, _liveMultiplier * 2)))
        : 1.0;
    return Transform.scale(
      scale: _pressedAt == null ? pulse : 1,
      child: PlayButton(
        label: _pressedAt != null
            ? 'Cashing out…'
            : flying
            ? 'Cash out ${formatPoints(asDouble(round['wager_amount']) * _liveMultiplier)} RP'
            : 'Launching…',
        color: Colors.green.shade600,
        onPressed: flying && !_busy ? _cashOut : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final round = _round;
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
        ValueListenableBuilder(
          valueListenable: _frame,
          builder: (context, _, __) => RepaintBoundary(child: _display()),
        ),
        ErrorBanner(error),
        if (_config == null && error != null)
          TextButton(onPressed: _load, child: const Text('Retry')),
        ValueListenableBuilder(
          valueListenable: _frame,
          builder: (context, _, __) => _playButton(),
        ),
        const SizedBox(height: 10),
        if (_history.isNotEmpty) ...[
          _historyStrip(),
          const SizedBox(height: 10),
        ],
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                        onPressed:
                            locked ? null : () => _target.text = target,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
