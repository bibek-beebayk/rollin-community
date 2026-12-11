import 'dart:async';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../social/social_widgets.dart';

/// Picks a player to message. Pops with the chat's [Room].
class NewMessageScreen extends StatefulWidget {
  final ApiClient api;

  const NewMessageScreen({super.key, required this.api});

  @override
  State<NewMessageScreen> createState() => _NewMessageScreenState();
}

class _NewMessageScreenState extends State<NewMessageScreen> {
  SocialApi get _social => SocialApi(widget.api);

  List<Person>? _people;
  String? _error;
  Timer? _debounce;
  String _query = '';
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final query = _query;
    try {
      // Connections are listed first.
      final page = await _social.searchPlayers('all', query: query);
      if (!mounted || query != _query) return;
      setState(() {
        _people = page.people;
        _error = null;
      });
    } catch (e) {
      if (mounted && query == _query) setState(() => _error = errorText(e));
    }
  }

  void _search(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _query = value.trim();
      _load();
    });
  }

  Future<void> _start(Person person) async {
    if (_opening) return;
    setState(() => _opening = true);
    await tryAction(context, () async {
      final room = await _social.directChat(person);
      if (mounted) Navigator.pop(context, room);
    });
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('New message')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TextField(
            onChanged: _search,
            decoration: const InputDecoration(
                hintText: 'Search players', prefixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 8),
          const Text(
              'Someone you aren’t connected with gets your message as a request.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          const SizedBox(height: 12),
          if (_opening) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!, textAlign: TextAlign.center),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ] else if (people == null)
            const Center(child: CircularProgressIndicator())
          else if (people.isEmpty)
            const Text('No players found.', textAlign: TextAlign.center)
          else
            for (final person in people)
              PersonRow(
                person: person,
                subtitle: person.connectionStatus == 'connected'
                    ? 'Connected'
                    : null,
                onTap: () => _start(person),
              ),
        ],
      ),
    );
  }
}
