import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../providers/auth_provider.dart';
import '../../services/reward_link_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/panels.dart';

/// Opens [RedeemRewardScreen] whenever a reward link is waiting.
class RewardLinkListener extends StatefulWidget {
  final Widget child;

  const RewardLinkListener({super.key, required this.child});

  @override
  State<RewardLinkListener> createState() => _RewardLinkListenerState();
}

class _RewardLinkListenerState extends State<RewardLinkListener> {
  @override
  void initState() {
    super.initState();
    RewardLinkService.pending.addListener(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    RewardLinkService.pending.removeListener(_open);
    super.dispose();
  }

  void _open() {
    final link = RewardLinkService.pending.value;
    if (link == null || !mounted) return;
    RewardLinkService.pending.value = null;
    Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RedeemRewardScreen(link: link)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Confirms a scratch or win reward and sends it for review.
class RedeemRewardScreen extends StatefulWidget {
  final RewardLink link;
  final ApiClient? api;
  final String? initialUsername;

  const RedeemRewardScreen(
      {super.key, required this.link, this.api, this.initialUsername});

  @override
  State<RedeemRewardScreen> createState() => _RedeemRewardScreenState();
}

class _RedeemRewardScreenState extends State<RedeemRewardScreen> {
  late final TextEditingController _username;
  String? _error;
  bool _sending = false;
  bool _confirmed = false;

  bool get _isWin => widget.link.source == 'win';

  @override
  void initState() {
    super.initState();
    _username = TextEditingController(
        text: widget.initialUsername ??
            context.read<AuthProvider>().user?.externalUserId?.trim() ??
            '');
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final username = _username.text.trim();
    if (username.isEmpty) {
      setState(() => _error = 'Hi-Rollin account username is required.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final link = widget.link;
    final api = widget.api ?? context.read<AuthProvider>().apiClient;
    try {
      await api.post('/api/rewards/scratch-redemptions/', body: {
        'source': link.source,
        'amount': link.amount,
        'reward_id': link.rewardId,
        'expires': link.expires,
        'signature': link.signature,
        'hi_rollin_username': username,
        'query_params': link.query,
      });
      if (mounted) setState(() => _confirmed = true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _isWin ? 'Win Bonus' : 'Scratch Reward';
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Panel(
            borderColor: AppTheme.accent.withValues(alpha: 0.5),
            child: Column(
              children: [
                Text(_confirmed ? '✅' : '🎁',
                    style: const TextStyle(fontSize: 48)),
                const SizedBox(height: 10),
                Text(
                  formatMoney(double.parse(widget.link.amount)),
                  style: const TextStyle(
                      fontSize: 36, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  _confirmed
                      ? 'Your ${name.toLowerCase()} has been recorded.'
                      : 'Review your ${name.toLowerCase()} and confirm redemption.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          if (_confirmed)
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            )
          else ...[
            TextField(
              controller: _username,
              enabled: !_sending,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Hi-Rollin username',
                errorText: _error,
                errorMaxLines: 4,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _sending ? null : _confirm,
              child: Text(_sending ? 'Confirming...' : 'Confirm Redemption'),
            ),
          ],
        ],
      ),
    );
  }
}
