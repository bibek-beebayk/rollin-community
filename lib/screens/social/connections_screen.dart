import 'dart:async';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/social.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import 'social_widgets.dart';

enum ConnectionsTab { discover, connected, sent }

/// Find players, answer requests and manage connections.
class ConnectionsScreen extends StatefulWidget {
  final ApiClient api;
  final int myId;

  const ConnectionsScreen({super.key, required this.api, required this.myId});

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> {
  SocialApi get _social => SocialApi(widget.api);

  ConnectionsTab _tab = ConnectionsTab.discover;
  String _query = '';
  Timer? _debounce;
  List<Connection> _connections = [];
  PeoplePage _discover = const PeoplePage([]);
  PeoplePage _connected = const PeoplePage([]);
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  /// People with a request in progress.
  final Set<int> _busy = {};

  /// Discards the results of a search that has since been replaced.
  int _request = 0;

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
    final request = ++_request;
    final social = _social;
    try {
      final results = await Future.wait<Object>([
        social.connections(),
        social.searchPlayers('not_connected', query: _query),
        social.searchPlayers('connected', query: _query),
      ]);
      if (!mounted || request != _request) return;
      setState(() {
        _connections = results[0] as List<Connection>;
        _discover = results[1] as PeoplePage;
        _connected = results[2] as PeoplePage;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  void _search(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _query = value.trim();
      _load();
    });
  }

  Future<void> _loadMore() async {
    final request = _request;
    final discovering = _tab == ConnectionsTab.discover;
    final current = discovering ? _discover : _connected;
    setState(() => _loadingMore = true);
    PeoplePage? next;
    await tryAction(context, () async {
      next = await _social.searchPlayers(
          discovering ? 'not_connected' : 'connected',
          query: _query,
          offset: current.people.length);
    });
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      final page = next;
      if (page == null || request != _request) return;
      final merged = PeoplePage([...current.people, ...page.people],
          total: page.total, hasMore: page.hasMore);
      discovering ? _discover = merged : _connected = merged;
    });
  }

  Future<void> _act(int userId, Future<void> Function() action) async {
    setState(() => _busy.add(userId));
    await tryAction(context, action);
    // Reload either way: a failure usually means the list was out of date.
    if (mounted) await _load();
    if (mounted) setState(() => _busy.remove(userId));
  }

  Future<void> _disconnect(Person person) async {
    final confirmed = await confirmAction(context,
        title: 'Disconnect?',
        message: 'Remove ${person.username} from your connections?',
        action: 'Disconnect');
    if (!confirmed || !mounted) return;
    await _act(person.id, () => _social.disconnect(person.id));
  }

  Future<void> _openProfile(Person person) async {
    await openProfile(context, widget.api, widget.myId, person.id);
    if (mounted) await _load();
  }

  Connection? _incomingFrom(int userId) {
    for (final connection in _connections) {
      if (connection.isIncoming(widget.myId) &&
          connection.requester.id == userId) {
        return connection;
      }
    }
    return null;
  }

  Widget _row(Person person, List<Widget> actions, {String? subtitle}) =>
      PersonRow(
        key: ValueKey('person-${person.id}'),
        person: person,
        subtitle: subtitle,
        onTap: () => _openProfile(person),
        actions: actions,
      );

  Widget _discoverRow(Person person) {
    final busy = _busy.contains(person.id);
    final incoming = _incomingFrom(person.id);
    return _row(person, [
      if (incoming != null)
        FilledButton(
          onPressed: busy
              ? null
              : () => _act(person.id, () => _social.accept(incoming.id)),
          child: const Text('Accept'),
        )
      else if (person.connectionStatus == 'pending_outgoing')
        OutlinedButton(
          onPressed: busy
              ? null
              : () => _act(person.id, () => _social.disconnect(person.id)),
          child: const Text('Unsend'),
        )
      else if (person.connectionStatus == 'none' ||
          person.connectionStatus == 'rejected')
        FilledButton(
          onPressed: busy
              ? null
              : () => _act(person.id, () => _social.connect(person.id)),
          child: const Text('Connect'),
        ),
    ]);
  }

  List<Widget> _list() {
    final List<Widget> rows;
    final String empty;
    PeoplePage? page;
    switch (_tab) {
      case ConnectionsTab.discover:
        page = _discover;
        rows = [for (final person in _discover.people) _discoverRow(person)];
        empty = 'No players found.';
      case ConnectionsTab.connected:
        page = _connected;
        rows = [
          for (final person in _connected.people)
            _row(person, [
              OutlinedButton(
                onPressed: _busy.contains(person.id)
                    ? null
                    : () => _disconnect(person),
                child: const Text('Disconnect'),
              ),
            ]),
        ];
        empty = _query.isEmpty
            ? 'You have no connections yet.'
            : 'No connections match.';
      case ConnectionsTab.sent:
        final query = _query.toLowerCase();
        rows = [
          for (final connection in _connections)
            if (connection.isOutgoing(widget.myId) &&
                connection.receiver.username.toLowerCase().contains(query))
              _row(connection.receiver, [
                OutlinedButton(
                  onPressed: _busy.contains(connection.receiver.id)
                      ? null
                      : () => _act(connection.receiver.id,
                          () => _social.disconnect(connection.receiver.id)),
                  child: const Text('Unsend'),
                ),
              ], subtitle: 'Waiting for a reply'),
        ];
        empty = 'No requests waiting for a reply.';
    }
    return [
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(empty,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textSecondary)),
        ),
      ...rows,
      if (page != null && page.hasMore)
        TextButton(
          onPressed: _loadingMore ? null : _loadMore,
          child: Text(_loadingMore ? 'Loading...' : 'Show more'),
        ),
    ];
  }

  List<Widget> _requests() {
    final incoming = _connections
        .where((connection) => connection.isIncoming(widget.myId))
        .toList();
    if (incoming.isEmpty) return const [];
    return [
      SectionTitle('Requests (${incoming.length})'),
      for (final connection in incoming)
        PersonRow(
          key: ValueKey('request-${connection.id}'),
          person: connection.requester,
          subtitle: 'Wants to connect',
          onTap: () => _openProfile(connection.requester),
          actions: [
            IconButton(
              tooltip: 'Reject',
              icon: const Icon(Icons.close),
              onPressed: _busy.contains(connection.requester.id)
                  ? null
                  : () => _act(connection.requester.id,
                      () => _social.reject(connection.id)),
            ),
            IconButton.filled(
              tooltip: 'Accept',
              icon: const Icon(Icons.check),
              onPressed: _busy.contains(connection.requester.id)
                  ? null
                  : () => _act(connection.requester.id,
                      () => _social.accept(connection.id)),
            ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final sent = _connections
        .where((connection) => connection.isOutgoing(widget.myId))
        .length;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Connections')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextField(
              onChanged: _search,
              decoration: const InputDecoration(
                  hintText: 'Search players',
                  prefixIcon: Icon(Icons.search)),
            ),
            const SizedBox(height: 12),
            SegmentedButton<ConnectionsTab>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment(
                    value: ConnectionsTab.discover, label: Text('Discover')),
                const ButtonSegment(
                    value: ConnectionsTab.connected, label: Text('Connected')),
                ButtonSegment(
                    value: ConnectionsTab.sent,
                    label: Text(sent == 0 ? 'Sent' : 'Sent ($sent)')),
              ],
              selected: {_tab},
              onSelectionChanged: (choice) =>
                  setState(() => _tab = choice.first),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null) ...[
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ] else ...[
              ..._requests(),
              ..._list(),
            ],
          ],
        ),
      ),
    );
  }
}
