/// Pieces shared by the four game screens.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../services/points_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/game_sounds.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';

/// A page frame with the balance, mute button and rules.
class GameScaffold extends StatelessWidget {
  final String title;
  final double? balance;
  final String rulesTitle;
  final List<String> rules;
  final Widget? rulesExtra;
  final List<Widget> children;

  const GameScaffold({
    super.key,
    required this.title,
    required this.balance,
    required this.rules,
    required this.children,
    this.rulesTitle = 'How to play',
    this.rulesExtra,
  });

  void _showRules(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              SectionTitle(rulesTitle),
              for (final rule in rules)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('•  $rule'),
                ),
              if (rulesExtra != null) rulesExtra!,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(title),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: GameSounds.muted,
            builder: (context, muted, _) => IconButton(
              icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
              tooltip: muted ? 'Unmute sound' : 'Mute sound',
              onPressed: GameSounds.toggle,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'How to play',
            onPressed: () => _showRules(context),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  balance == null
                      ? 'Loading balance…'
                      : '⭐ ${formatPoints(balance!)} RP',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      color: AppTheme.accent, fontWeight: FontWeight.bold),
                ),
              ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps the Reward Points balance a game screen shows.
mixin GameBalance<T extends StatefulWidget> on State<T> {
  ApiClient get api;

  double? balance;
  String? error;

  Future<void> loadBalance() async {
    try {
      final result = await PointsService(api).getBalance();
      if (mounted) setState(() => balance = result.balance.toDouble());
    } catch (e) {
      debugPrint('Could not load balance: $e');
    }
  }

  /// The server's figure after a round.
  void applyBalance(dynamic value) {
    if (value != null && mounted) setState(() => balance = asDouble(value));
  }

  void showError(Object e) {
    if (mounted) setState(() => error = errorText(e));
  }

  /// Until the balance is known the server decides.
  bool canAfford(num amount) => balance == null || amount <= balance!;

  /// Unwrapped response data.
  Future<dynamic> getData(String path) async =>
      unwrapData(await api.get(path));

  Future<Map<String, dynamic>> postData(
          String path, Map<String, dynamic> body) async =>
      asMap(unwrapData(await api.post(path, body: body)));
}

/// Identifies one tap, so a retried request can't charge twice.
String newRequestId(String game) =>
    '$game-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}';

class ErrorBanner extends StatelessWidget {
  final String? message;

  const ErrorBanner(this.message, {super.key});

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent)),
        );
}

/// A row of choices, one selected. A null [onChanged] disables them.
class ChoiceRow<T> extends StatelessWidget {
  final String label;
  final List<T> options;
  final T? selected;
  final String Function(T) text;
  final ValueChanged<T>? onChanged;

  const ChoiceRow({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.text,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 12)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final option in options)
                  ChoiceChip(
                    label: Text(text(option)),
                    selected: option == selected,
                    onSelected: onChanged == null
                        ? null
                        : (_) => onChanged!(option),
                  ),
              ],
            ),
          ],
        ),
      );
}

/// A typed amount with quick picks.
class AmountInput extends StatelessWidget {
  final TextEditingController controller;
  final List<int> quickAmounts;
  final bool enabled;
  final VoidCallback onChanged;

  const AmountInput({
    super.key,
    required this.controller,
    required this.quickAmounts,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            enabled: enabled,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                labelText: 'Play amount (RP)', isDense: true),
            onChanged: (_) => onChanged(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final amount in quickAmounts)
                ActionChip(
                  label: Text('$amount'),
                  onPressed: enabled
                      ? () {
                          controller.text = '$amount';
                          onChanged();
                        }
                      : null,
                ),
            ],
          ),
        ],
      );
}

/// The large button each game is played with.
class PlayButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  const PlayButton(
      {super.key, required this.label, required this.onPressed, this.color});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          backgroundColor: color,
        ),
        child: Text(label,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      );
}

/// Lets the player choose how many automatic rounds to run.
Future<int?> pickAutoplayRounds(BuildContext context) => showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Autoplay'),
        children: [
          for (final count in const [5, 10, 20])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, count),
              child: Text('$count rounds'),
            ),
        ],
      ),
    );
