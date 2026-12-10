import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/onboarding_service.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_button.dart';

/// Shows onboarding to players who haven't completed it, then [child].
class OnboardingGate extends StatefulWidget {
  final Widget child;
  final OnboardingService? service;

  const OnboardingGate({super.key, required this.child, this.service});

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  late final OnboardingService _service;
  bool? _needsOnboarding;

  @override
  void initState() {
    super.initState();
    _service = widget.service ??
        OnboardingService(context.read<AuthProvider>().apiClient);
    _check();
  }

  Future<void> _check() async {
    bool needed;
    try {
      needed = !await _service.isCompleted();
    } catch (e) {
      // Never lock someone out of the app over this check.
      debugPrint('Onboarding check failed: $e');
      needed = false;
    }
    if (mounted) setState(() => _needsOnboarding = needed);
  }

  @override
  Widget build(BuildContext context) {
    switch (_needsOnboarding) {
      case null:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case true:
        return OnboardingScreen(
          service: _service,
          onFinished: () => setState(() => _needsOnboarding = false),
        );
      case false:
        return widget.child;
    }
  }
}

/// A welcome page followed by suggested players to connect with.
class OnboardingScreen extends StatefulWidget {
  final OnboardingService service;
  final VoidCallback onFinished;

  const OnboardingScreen(
      {super.key, required this.service, required this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _showWelcome = true;
  bool _loading = true;
  bool _finishing = false;
  String? _error;
  List<SuggestedPlayer> _players = const [];
  final Set<int> _requested = {};
  final Set<int> _sending = {};

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
  }

  Future<void> _loadSuggestions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final players = await widget.service.getSuggestedPlayers();
      if (!mounted) return;
      setState(() => _players = players);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load suggestions.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    // Only bookkeeping, so a failure here doesn't matter to the player.
    try {
      await widget.service.markSuggestionsSeen();
    } catch (e) {
      debugPrint('Could not record that suggestions were seen: $e');
    }
  }

  Future<void> _connect(SuggestedPlayer player) async {
    setState(() {
      _sending.add(player.id);
      _error = null;
    });
    try {
      await widget.service.sendConnectionRequest(player.id);
      if (mounted) setState(() => _requested.add(player.id));
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _sending.remove(player.id));
    }
  }

  Future<void> _finish() async {
    setState(() {
      _finishing = true;
      _error = null;
    });
    try {
      await widget.service.complete();
      if (mounted) widget.onFinished();
    } catch (e) {
      if (mounted) {
        setState(() {
          _finishing = false;
          _error = 'Could not finish setup. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _showWelcome ? _buildWelcome() : _buildSuggestions(),
        ),
      ),
    );
  }

  Widget _buildWelcome() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.celebration_outlined,
            size: 72, color: AppTheme.accent),
        const SizedBox(height: 24),
        const Text(
          'Welcome to Rollin Community!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text(
          'Play games, earn rewards, connect and be part of the Rollin family.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 32),
        CustomButton(
          text: "Let's Go!",
          onPressed: () => setState(() => _showWelcome = false),
        ),
      ],
    );
  }

  Widget _buildSuggestions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Meet other players',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Build your circle, discover shared interests, and open direct conversations.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          const SizedBox(height: 8),
        ],
        Expanded(child: _buildList()),
        const SizedBox(height: 12),
        CustomButton(text: 'Finish', isLoading: _finishing, onPressed: _finish),
        TextButton(
          onPressed: _finishing ? null : _finish,
          child: const Text('Skip for now'),
        ),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_players.isEmpty) {
      return const Center(
        child: Text(
          'No player suggestions are available right now.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }
    return ListView.separated(
      itemCount: _players.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final player = _players[index];
        final requested = _requested.contains(player.id);
        final sending = _sending.contains(player.id);
        return Material(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppTheme.primary,
              backgroundImage: player.avatarUrl != null
                  ? NetworkImage(player.avatarUrl!)
                  : null,
              child: player.avatarUrl == null && player.username.isNotEmpty
                  ? Text(player.username[0].toUpperCase())
                  : null,
            ),
            title: Text(player.username,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(player.headline),
            trailing: FilledButton(
              onPressed:
                  requested || sending ? null : () => _connect(player),
              child: Text(requested
                  ? 'Requested'
                  : sending
                      ? 'Sending...'
                      : 'Connect'),
            ),
          ),
        );
      },
    );
  }
}
