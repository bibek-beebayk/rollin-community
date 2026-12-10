import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../api/api_client.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import '../../models/games.dart' show formatMultiplier;
import 'game_widgets.dart';

const _suits = {'hearts': '♥', 'diamonds': '♦', 'clubs': '♣', 'spades': '♠'};

String cardText(dynamic card) {
  final map = asMap(card);
  return '${asString(map['rank'])}${_suits[map['suit']] ?? ''}';
}

class HiLoScreen extends StatefulWidget {
  final ApiClient api;

  const HiLoScreen({super.key, required this.api});

  @override
  State<HiLoScreen> createState() => _HiLoScreenState();
}

class _HiLoScreenState extends State<HiLoScreen> with GameBalance {
  @override
  ApiClient get api => widget.api;

  final _amount = TextEditingController(text: '5');
  Map<String, dynamic>? _config;

  /// The round in progress, if any.
  Map<String, dynamic>? _round;
  Map<String, dynamic>? _card;
  String? _message;
  Color _messageColor = Colors.white;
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
      try {
        await _resume();
        await loadBalance();
      } catch (_) {
        // The original error is already shown.
      }
    }
    if (mounted) setState(() => _busy = false);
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
      final round = await postData('/api/hilo/play/', {
        'wager_amount': amount,
        'client_request_id': newRequestId('hilo'),
      });
      GameSounds.play(GameSound.start);
      if (!mounted) return;
      setState(() {
        _round = round;
        _card = asMap(round['current_card']);
        _message = 'Higher or lower?';
        _messageColor = Colors.white;
      });
      // The stake leaves the balance when the card is dealt.
      loadBalance();
    });
  }

  Future<void> _predict(String direction) => _act(() async {
        HapticFeedback.selectionClick();
        final result = await postData('/api/hilo/predict/', {
          'prediction': direction,
          'step_index': asInt(_round?['steps_taken']),
        });
        if (!mounted) return;
        final step = asMap(result['step']);
        final round = asMap(result['round']);
        final outcome = step['outcome'];
        setState(() => _card = asMap(step['to_card']));
        if (round['status'] != 'active') {
          _finish(round);
          return;
        }
        GameSounds.play(outcome == 'win' ? GameSound.win : GameSound.stop);
        setState(() {
          _round = round;
          _message = outcome == 'win' ? 'Correct!' : 'Same rank - push';
          _messageColor =
              outcome == 'win' ? Colors.greenAccent : AppTheme.accent;
        });
      });

  Future<void> _cashOut() => _act(() async {
        final round = await postData('/api/hilo/cashout/', {});
        if (mounted) _finish(round);
      });

  void _finish(Map<String, dynamic> round) {
    final won = round['status'] == 'cashed_out';
    GameSounds.play(won ? GameSound.bigWin : GameSound.lose);
    HapticFeedback.mediumImpact();
    setState(() {
      _round = null;
      _message = !won
          ? 'Wrong - round lost'
          : '${asBool(round['capped']) ? 'Max multiplier! Paid out' : 'Cashed out'} ${formatPoints(asDouble(round['payout_amount']))} RP';
      _messageColor = won ? Colors.greenAccent : Colors.redAccent;
    });
    applyBalance(round['balance_after']);
    _loadHistory();
  }

  Widget _cardFace() {
    final card = _card;
    final red = card?['suit'] == 'hearts' || card?['suit'] == 'diamonds';
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: Container(
        key: ValueKey('${card?['rank']}-${card?['suit']}'),
        width: 130,
        height: 180,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: card == null ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          card == null ? '?' : cardText(card),
          style: TextStyle(
            fontSize: 46,
            fontWeight: FontWeight.bold,
            color: card == null
                ? Colors.white
                : red
                    ? Colors.red.shade700
                    : Colors.black,
          ),
        ),
      ),
    );
  }

  Widget _predictButton(String direction, String label, IconData icon) {
    final odds = asMap(asMap(_round?['odds'])[direction]);
    final available = asBool(odds['available']);
    final next =
        asDouble(_round?['multiplier'], 1) * asDouble(odds['multiplier']);
    return Expanded(
      child: FilledButton(
        onPressed: !_busy && available ? () => _predict(direction) : null,
        style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 10)),
        child: Column(
          children: [
            Icon(icon),
            Text(label,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(
              available
                  ? '${(asDouble(odds['probability']) * 100).toStringAsFixed(1)}% · ${formatMultiplier(next)}'
                  : 'Not possible',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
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
    return GameScaffold(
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
        Panel(
          child: Column(
            children: [
              Text(
                round == null
                    ? 'Deal a card to start'
                    : '${formatMultiplier(asDouble(round['multiplier'], 1))} · streak ${asInt(round['streak'])}',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              _cardFace(),
              const SizedBox(height: 12),
              Text(_message ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: _messageColor, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        ErrorBanner(error),
        if (_config == null && error != null)
          TextButton(onPressed: _load, child: const Text('Retry')),
        if (round != null) ...[
          Row(
            children: [
              _predictButton('lower', 'Lower', Icons.arrow_downward),
              const SizedBox(width: 12),
              _predictButton('higher', 'Higher', Icons.arrow_upward),
            ],
          ),
          const SizedBox(height: 10),
          PlayButton(
            label: canCashOut
                ? 'Cash out ${formatPoints(asDouble(round['potential_payout']))} RP'
                : 'Cash out (win one first)',
            color: Colors.green.shade700,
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
          PlayButton(
            label: _busy ? 'Dealing…' : 'Deal',
            onPressed: _config != null && !_busy ? _deal : null,
          ),
        ],
        if (_history.isNotEmpty) ...[
          const SectionTitle('Recent rounds'),
          for (final item in _history.take(10)) _historyRow(item),
        ],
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
