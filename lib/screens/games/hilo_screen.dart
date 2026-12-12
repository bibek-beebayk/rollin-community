import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../api/api_client.dart';
import '../../theme/player_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import '../../widgets/player_ui.dart';
import '../../models/games.dart' show formatMultiplier;
import 'game_widgets.dart';
import 'hilo_table.dart';
import 'slots_machine.dart' show CoinBurst;

class HiLoScreen extends StatefulWidget {
  final ApiClient api;

  const HiLoScreen({super.key, required this.api});

  @override
  State<HiLoScreen> createState() => _HiLoScreenState();
}

class _HiLoScreenState extends State<HiLoScreen>
    with GameBalance, TickerProviderStateMixin {
  @override
  ApiClient get api => widget.api;

  final _amount = TextEditingController(text: '5');
  Map<String, dynamic>? _config;

  /// The round in progress, if any.
  Map<String, dynamic>? _round;
  Map<String, dynamic>? _card;
  String? _message;
  Color _messageColor = Colors.white;

  /// Cards already played this round, with how each call went.
  final List<({Map<String, dynamic> card, String? outcome})> _trail = [];

  /// How the card on show was called, which decides its glow and effects.
  String? _outcome;

  /// The call waiting for its card.
  String? _calling;

  /// 0 shows the card's face, 1 its back.
  late final _flip = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 170));

  /// The card stirring while the server draws.
  late final _wait = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320));

  /// The burst, shake or coins after a result.
  late final _effect = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300));
  List<Map<String, dynamic>> _history = [];
  bool _busy = false;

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
    _amount.dispose();
    _flip.dispose();
    _wait.dispose();
    _effect.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final config = asMap(await getData('/api/hilo/config/'));
      if (mounted) setState(() => _config = config);
      await _resume();
    } catch (e) {
      showError(e);
    }
  }

  /// Picks up a round left unfinished, here or on the website.
  Future<void> _resume() async {
    final current = asMap(await getData('/api/hilo/current/'));
    if (!mounted) return;
    setState(() {
      _round = current['status'] == 'active' ? current : null;
      if (_round != null) _card = asMap(current['current_card']);
    });
  }

  Future<void> _loadHistory() async {
    try {
      final history = asList(await getData('/api/hilo/history/'), (m) => m);
      if (mounted) setState(() => _history = history);
    } catch (e) {
      debugPrint('Hi-Lo history unavailable: $e');
    }
  }

  /// Runs one request. On failure the server is asked where the round stands,
  /// since the action may have gone through.
  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      showError(e);
      // Turn the card back over.
      _wait.reset();
      _flip.reverse();
      if (mounted) setState(() => _message = null);
      try {
        await _resume();
        await loadBalance();
      } catch (_) {
        // The original error is already shown.
      }
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _calling = null;
      });
    }
  }

  /// Turns the card face down at once, so a tap is answered before the server
  /// is. The returned function waits for both, then turns up [next]'s card.
  Future<void> Function(Map<String, dynamic>) _turnDown() {
    GameSounds.play(GameSound.flip);
    _effect.reset();
    final down = _flip.forward().then((_) {
      if (_flip.value == 1) _wait.repeat(reverse: true);
    });
    return (next) async {
      await down;
      if (!mounted) return;
      _wait.reset();
      setState(() => _card = next);
      GameSounds.play(GameSound.flip);
      await _flip.reverse();
    };
  }

  Future<void> _deal() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final min = asDouble(_config?['min_wager'], 1);
    final max = asDouble(_config?['max_wager'], 1000);
    if (amount < min || amount > max) {
      setState(() => error =
          'Enter between ${formatPoints(min)} and ${formatPoints(max)}.');
      return;
    }
    if (!canAfford(amount)) {
      setState(
          () => error = 'You do not have enough Reward Points for this play.');
      return;
    }
    FocusScope.of(context).unfocus();
    await _act(() async {
      HapticFeedback.mediumImpact();
      setState(() {
        _trail.clear();
        _outcome = null;
        _message = 'Dealing…';
        _messageColor = PlayerColors.muted;
      });
      final turnUp = _turnDown();
      final round = await postData('/api/hilo/play/', {
        'wager_amount': amount,
        'client_request_id': newRequestId('hilo'),
      });
      if (!mounted) return;
      await turnUp(asMap(round['current_card']));
      if (!mounted) return;
      setState(() {
        _round = round;
        _message = 'Higher or lower?';
        _messageColor = Colors.white;
      });
      // The stake leaves the balance when the card is dealt.
      loadBalance();
    });
  }

  Future<void> _predict(String direction) => _act(() async {
        HapticFeedback.mediumImpact();
        final from = _card;
        final fromOutcome = _outcome;
        setState(() {
          _calling = direction;
          _outcome = null;
          _message = direction == 'higher' ? 'Higher…?' : 'Lower…?';
          _messageColor = PlayerColors.muted;
        });
        final turnUp = _turnDown();
        final result = await postData('/api/hilo/predict/', {
          'prediction': direction,
          'step_index': asInt(_round?['steps_taken']),
        });
        if (!mounted) return;
        final step = asMap(result['step']);
        final round = asMap(result['round']);
        final outcome = step['outcome']?.toString();
        if (from != null) _trail.add((card: from, outcome: fromOutcome));
        await turnUp(asMap(step['to_card']));
        if (!mounted) return;
        setState(() => _outcome = outcome);
        if (round['status'] != 'active') {
          _finish(round);
          return;
        }
        _effect.forward(from: 0);
        GameSounds.play(outcome == 'win' ? GameSound.win : GameSound.stop);
        HapticFeedback.lightImpact();
        setState(() {
          _round = round;
          _message = outcome == 'win' ? 'Correct!' : 'Same rank - push';
          _messageColor = outcome == 'win' ? winColor : PlayerColors.gold;
        });
      });

  Future<void> _cashOut() => _act(() async {
        HapticFeedback.mediumImpact();
        setState(() {
          _message = 'Cashing out…';
          _messageColor = PlayerColors.gold;
        });
        final round = await postData('/api/hilo/cashout/', {});
        if (mounted) _finish(round);
      });

  void _finish(Map<String, dynamic> round) {
    final won = round['status'] == 'cashed_out';
    GameSounds.play(won ? GameSound.bigWin : GameSound.lose);
    won ? HapticFeedback.heavyImpact() : HapticFeedback.vibrate();
    _effect.forward(from: 0);
    setState(() {
      _round = null;
      _outcome = won ? 'cashout' : 'loss';
      _message = !won
          ? 'Wrong - round lost'
          : '${asBool(round['capped']) ? 'Max multiplier! Paid out' : 'Cashed out'} ${formatPoints(asDouble(round['payout_amount']))} RP';
      _messageColor = won ? winColor : loseColor;
    });
    applyBalance(round['balance_after']);
    _loadHistory();
  }

  /// The multiplier, the card between deck and table, and what's happened.
  Widget _table() {
    final round = _round;
    final glow = switch (_outcome) {
      'win' || 'cashout' => winColor,
      'push' => PlayerColors.gold,
      'loss' => loseColor,
      _ => null,
    };
    final streak = asInt(round?['streak']);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const RadialGradient(
          radius: 0.95,
          colors: [Color(0xFF4C1D95), Color(0xFF180C36)],
        ),
        border: Border.all(
            color: glow ?? PlayerColors.border, width: glow == null ? 1 : 2),
      ),
      child: Column(
        children: [
          if (round == null)
            SizedBox(
              height: 62,
              child: Center(
                child: Text('Deal a card to start',
                    style: displayStyle(context, 18, color: Colors.white)),
              ),
            )
          else
            SizedBox(
              height: 62,
              child: Column(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    // Drop the old figure at once, so the two don't overlap.
                    layoutBuilder: (current, _) => current!,
                    transitionBuilder: (child, animation) => ScaleTransition(
                        scale: Tween(begin: 1.6, end: 1.0).animate(animation),
                        child:
                            FadeTransition(opacity: animation, child: child)),
                    child: Text(
                      formatMultiplier(asDouble(round['multiplier'], 1)),
                      key: ValueKey(round['multiplier']),
                      style: displayStyle(context, 34,
                          color: PlayerColors.gold),
                    ),
                  ),
                  Text(
                      streak == 0
                          ? 'No streak yet'
                          : '${'🔥' * math.min(streak, 5)} $streak in a row',
                      style: const TextStyle(
                          fontSize: 12, color: PlayerColors.muted)),
                ],
              ),
            ),
          // Full width, so the deck sits beside the card.
          SizedBox(
            width: double.infinity,
            height: 226,
            child: AnimatedBuilder(
              animation: Listenable.merge([_flip, _wait, _effect]),
              builder: (context, _) {
                final stir = _wait.isAnimating ? _wait.value - 0.5 : 0.0;
                final t = _effect.value;
                // A wrong call rattles the card.
                final shake = _outcome == 'loss' && _effect.isAnimating
                    ? math.sin(t * 55) * 12 * math.max(0, 1 - t * 2)
                    : 0.0;
                final pop = glow != null && _outcome != 'loss' && t < 0.3
                    ? math.sin(t / 0.3 * math.pi) * 0.08
                    : 0.0;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (glow != null && _outcome != 'loss')
                      Positioned.fill(
                          child: CustomPaint(painter: CardBurst(t, glow))),
                    const Positioned(left: 6, child: _Deck()),
                    Transform.translate(
                      offset: Offset(shake, stir * 6),
                      child: Transform.rotate(
                        angle: stir * 0.07,
                        child: Transform.scale(
                          scale: 1 + pop,
                          child: FlipCard(
                              card: _card, flip: _flip.value, glow: glow),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          SizedBox(
            height: 30,
            child: Center(
              child: Text(_message ?? '',
                  textAlign: TextAlign.center,
                  style: displayStyle(context, 19, color: _messageColor)),
            ),
          ),
          SizedBox(
            height: 54,
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                // Starts at the newest card when there are too many to fit.
                reverse: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final played in _trail)
                      TrailCard(played.card, outcome: played.outcome),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _callButton(
      String direction, String label, IconData icon, Color color) {
    final odds = asMap(asMap(_round?['odds'])[direction]);
    final available = asBool(odds['available']);
    final next =
        asDouble(_round?['multiplier'], 1) * asDouble(odds['multiplier']);
    return Expanded(
      child: CallButton(
        label: label,
        icon: icon,
        color: color,
        chance: available ? asDouble(odds['probability']) : null,
        pays: available ? formatMultiplier(next) : null,
        chosen: _calling == direction,
        onPressed: !_busy && available ? () => _predict(direction) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final round = _round;
    final quick = [
      for (final a in (_config?['wager_quick_amounts'] as List? ?? []))
        asInt(a)
    ];
    final canCashOut = asBool(round?['can_cash_out']);
    return Stack(
      children: [
        GameScaffold(
          title: 'Rollin Hi-Lo',
          balance: balance,
          rules: const [
            'Pick your play amount. One card is dealt face up.',
            'Call whether the next card is higher or lower. Ace is high and suits never matter.',
            'Every correct call raises your multiplier.',
            'Draw the same rank and you keep your multiplier and pick again.',
            'Cash out whenever you like. A wrong call ends the round and that play is lost.',
            'Reaching the maximum multiplier cashes out automatically.',
            'Each card is generated on the server when you make your call.',
          ],
          children: [
            _table(),
            ErrorBanner(error),
            if (_config == null && error != null)
              TextButton(onPressed: _load, child: const Text('Retry')),
            if (round != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _callButton('lower', 'Lower', Icons.arrow_downward,
                      const Color(0xFF60A5FA)),
                  const SizedBox(width: 12),
                  _callButton('higher', 'Higher', Icons.arrow_upward,
                      const Color(0xFFFF8A4C)),
                ],
              ),
              const SizedBox(height: 10),
              PlayButton(
                label: canCashOut
                    ? 'Cash out ${formatPoints(asDouble(round['potential_payout']))} RP'
                    : 'Cash out (win one first)',
                color: Colors.green.shade600,
                onPressed: canCashOut && !_busy ? _cashOut : null,
              ),
            ] else ...[
              AmountInput(
                controller: _amount,
                quickAmounts: quick,
                enabled: !_busy,
                onChanged: () => setState(() => error = null),
              ),
              const SizedBox(height: 10),
              GoldButton(
                _busy ? 'Dealing…' : 'Deal',
                large: true,
                onPressed: _config != null && !_busy ? _deal : null,
              ),
            ],
            if (_history.isNotEmpty) ...[
              const SectionTitle('Recent rounds'),
              for (final item in _history.take(10)) _historyRow(item),
            ],
          ],
        ),
        if (_outcome == 'cashout')
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _effect,
                builder: (context, _) => CustomPaint(
                  painter:
                      CoinBurst(age: _effect.value * CoinBurst.seconds, count: 60),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _historyRow(Map<String, dynamic> item) {
    final won = item['status'] == 'cashed_out';
    final steps = asList(item['steps'], (m) => m);
    final cards = [
      if (steps.isNotEmpty) cardText(steps.first['from_card']),
      for (final step in steps) cardText(step['to_card']),
    ].join(' → ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(cards, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(
            won
                ? '+${formatPoints(asDouble(item['payout_amount']))} RP'
                : '-${formatPoints(asDouble(item['wager_amount']))} RP',
            style: TextStyle(
                color: won ? Colors.greenAccent : Colors.white70,
                fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

/// The pile the cards come from.
class _Deck extends StatelessWidget {
  const _Deck();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 62,
        height: 90,
        child: Stack(
          children: [
            for (var i = 0; i < 3; i++)
              Positioned(
                left: i * 3,
                top: 6 - i * 3,
                width: 56,
                height: 80,
                child: const CardBack(scale: 0.45),
              ),
          ],
        ),
      );
}
