import 'dart:async';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/chat.dart';
import '../../services/social_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../social/social_widgets.dart';

/// The group directory, with requests to join.
class BrowseGroupsScreen extends StatefulWidget {
  final ApiClient api;

  const BrowseGroupsScreen({super.key, required this.api});

  @override
  State<BrowseGroupsScreen> createState() => _BrowseGroupsScreenState();
}

class _BrowseGroupsScreenState extends State<BrowseGroupsScreen> {
  SocialApi get _social => SocialApi(widget.api);

  List<GroupListing>? _groups;
  String? _error;
  Timer? _debounce;
  String _query = '';
  final Set<int> _busy = {};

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
      final groups = await _social.groups(query);
      if (!mounted || query != _query) return;
      setState(() {
        _groups = groups;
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

  Future<void> _join(GroupListing group) async {
    setState(() => _busy.add(group.id));
    await tryAction(context, () => _social.joinGroup(group.id));
    if (mounted) await _load();
    if (mounted) setState(() => _busy.remove(group.id));
  }

  Widget _row(GroupListing group) => Panel(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const CircleAvatar(
              backgroundColor: AppTheme.primary,
              child: Icon(Icons.group, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(group.name,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    [
                      '${group.members} members',
                      if (group.description.isNotEmpty) group.description,
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            switch (group.relation) {
              'member' || 'admin' => const Text('Joined'),
              'pending' => const Text('Requested'),
              _ => FilledButton(
                  onPressed:
                      _busy.contains(group.id) ? null : () => _join(group),
                  child: const Text('Join'),
                ),
            },
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Groups')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TextField(
            onChanged: _search,
            decoration: const InputDecoration(
                hintText: 'Search groups', prefixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[
            Text(_error!, textAlign: TextAlign.center),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ] else if (groups == null)
            const Center(child: CircularProgressIndicator())
          else if (groups.isEmpty)
            const Text('No groups found.', textAlign: TextAlign.center)
          else
            for (final group in groups) _row(group),
        ],
      ),
    );
  }
}
