import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/points_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';

/// Returns an error message, or null when [text] is a redeemable amount.
String? validateRedeemAmount(String text,
    {required int minimum, required double balance}) {
  final amount = int.tryParse(text.trim());
  if (amount == null || amount <= 0) {
    return 'Enter a valid whole number of points.';
  }
  if (amount < minimum) {
    return 'Minimum redemption is ${formatPoints(minimum)} RP.';
  }
  if (amount > balance) return 'You do not have enough Reward Points.';
  return null;
}

/// Bottom sheet that sends a points redemption request. Pops `true` once sent.
class RedeemPointsSheet extends StatefulWidget {
  final PointsService service;
  final double balance;
  final int minimum;

  /// Credit value of one point; zero hides the estimate.
  final double rate;

  const RedeemPointsSheet({
    super.key,
    required this.service,
    required this.balance,
    required this.minimum,
    required this.rate,
  });

  @override
  State<RedeemPointsSheet> createState() => _RedeemPointsSheetState();
}

class _RedeemPointsSheetState extends State<RedeemPointsSheet> {
  late final _amount =
      TextEditingController(text: '${widget.balance.floor()}');
  final _note = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setAmount(int value) => setState(() {
        _amount.text = '$value';
        _error = null;
      });

  Future<void> _submit() async {
    final invalid = validateRedeemAmount(_amount.text,
        minimum: widget.minimum, balance: widget.balance);
    setState(() => _error = invalid);
    if (invalid != null) return;

    setState(() => _sending = true);
    try {
      await widget.service.requestRedemption(
        pointsAmount: int.parse(_amount.text.trim()),
        note: _note.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final max = widget.balance.floor();
    final half = (max ~/ 2).clamp(widget.minimum, max);
    final entered = int.tryParse(_amount.text.trim()) ?? 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Redeem Reward Points',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(
              'Minimum ${formatPoints(widget.minimum)} RP'
              '${widget.rate > 0 ? ' · ${formatPoints((1 / widget.rate).round())} RP = \$1 credit' : ''}',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final option in [
                  ('Min', widget.minimum),
                  ('Half', half),
                  ('Max', max)
                ])
                  ActionChip(
                    label: Text(option.$1),
                    onPressed: _sending ? null : () => _setAmount(option.$2),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              enabled: !_sending,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Points to redeem',
                errorText: _error,
                errorMaxLines: 3,
                helperText: widget.rate > 0 && entered > 0
                    ? "You'll get about ${formatMoney(entered * widget.rate)} credit"
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              enabled: !_sending,
              maxLines: 2,
              decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'Any note for staff...'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _sending ? null : _submit,
              child: Text(_sending ? 'Submitting...' : 'Submit Request'),
            ),
          ],
        ),
      ),
    );
  }
}
