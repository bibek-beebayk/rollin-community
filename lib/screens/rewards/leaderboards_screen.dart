import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../api/api_client.dart';
import '../../models/leaderboard.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/json_parse.dart';
import '../../widgets/panels.dart';
import '../../widgets/rank_badge.dart';

enum Board {
  xp('Top XP'),
  wins('Biggest wins'),
  activity('Most active');

  final String label;
  const Board(this.label);

  String formatScore(double score) {
    if (this == Board.wins) return '${score.toStringAsFixed(2)}x';
    final whole = score.round();
    if (this == Board.xp) return '${formatPoints(whole)} XP';
    return '${formatPoints(whole)} ${whole == 1 ? 'round' : 'rounds'}';
  }
}

const _periods = [('all', 'All time'), ('month', 'This month'), ('week', 'This week')];

const _games = [
  (null, 'All games'),
  ('plinko', 'Plinko'),
  ('slots', '3x3'),
  ('hilo', 'Hi-Lo'),
  ('rocket', 'Rocket'),
];

String leaderboardPath(Board board, String period, String? game) {
  final query = {
    'board': board.name,
    'period': period,
    if (board == Board.wins && game != null) 'game': game,
  };
  return '/api/leaderboards/?${Uri(queryParameters: query).query}';
}

class LeaderboardsScreen extends StatefulWidget {
  final ApiClient? api;

  const LeaderboardsScreen({super.key, this.api});

  @override
  State<LeaderboardsScreen> createState() => _LeaderboardsScreenState();
}

class _LeaderboardsScreenState extends State<LeaderboardsScreen> {
  late final ApiClient _api;
  Board _board = Board.xp;
  String _period = 'all';
  String? _game;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? context.read<AuthProvider>().apiClient;
  }

  @override
  Widget build(BuildContext context) {
    final path = leaderboardPath(_board, _period, _game);
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Leaderboards')),
      body: Column(
        children: [
          _chips([
            for (final board in Board.values)
              (board.label, board == _board, () => setState(() => _board = board)),
          ]),
          _chips([
            for (final (key, label) in _periods)
              (label, key == _period, () => setState(() => _period = key)),
          ]),
          if (_board == Board.wins)
            _chips([
              for (final (key, label) in _games)
                (label, key == _game, () => setState(() => _game = key)),
            ]),
          Expanded(
            child: AsyncView<Leaderboard>(
              key: ValueKey(path),
              load: () async => Leaderboard.fromJson(
                  asMap(unwrapData(await _api.get(path)))),
              builder: (context, data, _) => _content(data),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chips(List<(String, bool, VoidCallback)> options) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (final (label, selected, onTap) in options)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (_) => onTap(),
                ),
              ),
          ],
        ),
      );

  List<Widget> _content(Leaderboard data) {
    final resets = data.resetsAt;
    final me = data.myEntry;
    final podium = data.entries.take(3).toList();
    final rest = data.entries.skip(3).toList();

    return [
      if (_period != 'all' && resets != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            describeTiming(
                _period == 'week' ? 'weekly' : 'monthly', resets, DateTime.now()),
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      if (data.eligible)
        Panel(
          borderColor: AppTheme.accent.withValues(alpha: 0.5),
          child: me == null
              ? const Text(
                  "You're not ranked yet. Play a round or finish a challenge to join the board.")
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your position: #${me.rank} of ${data.total}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(data.gapToNext == null
                        ? '${_board.formatScore(me.score)} · You lead the board'
                        : '${_board.formatScore(me.score)} · ${_board.formatScore(data.gapToNext!)} to move up'),
                  ],
                ),
        ),
      if (data.entries.isEmpty)
        Panel(
          child: Text(_period == 'all'
              ? 'No rankings yet.'
              : 'A fresh ${_period == 'week' ? 'week' : 'month'} just started. Play a round to take the lead.'),
        )
      else
        _Podium(entries: podium, board: _board),
      for (final entry in rest) _row(entry, isMe: entry.userId == me?.userId),
      if (me != null && me.rank > data.entries.length) ...[
        const Center(child: Text('• • •')),
        const SizedBox(height: 8),
        _row(me, isMe: true),
      ],
    ];
  }

  Widget _row(LeaderboardEntry entry, {required bool isMe}) => Panel(
        borderColor: isMe ? AppTheme.accent : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 40, child: Text('#${entry.rank}')),
            _Avatar(entry, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isMe ? '${entry.username} (You)' : entry.username,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    [
                      entry.tierLabel,
                      if (_board == Board.wins && entry.achievedAt != null)
                        formatRelativeTime(entry.achievedAt!, DateTime.now()),
                    ].join(' · '),
                    style: TextStyle(
                        color: tierColor(entry.tierSlug), fontSize: 12),
                  ),
                ],
              ),
            ),
            Text(_board.formatScore(entry.score),
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );
}

class _Avatar extends StatelessWidget {
  final LeaderboardEntry entry;
  final double radius;

  const _Avatar(this.entry, {required this.radius});

  @override
  Widget build(BuildContext context) {
    final url = entry.avatarUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.primary,
      backgroundImage: url != null ? NetworkImage(url) : null,
      child: url == null && entry.username.isNotEmpty
          ? Text(entry.username[0].toUpperCase())
          : null,
    );
  }
}

/// The top three, with first place in the middle.
class _Podium extends StatelessWidget {
  final List<LeaderboardEntry> entries;
  final Board board;

  const _Podium({required this.entries, required this.board});

  @override
  Widget build(BuildContext context) {
    Widget place(int index) {
      if (index >= entries.length) return const Expanded(child: SizedBox());
      final entry = entries[index];
      final first = index == 0;
      return Expanded(
        child: Column(
          children: [
            Text(const ['🥇', '🥈', '🥉'][index],
                style: TextStyle(fontSize: first ? 30 : 22)),
            const SizedBox(height: 6),
            _Avatar(entry, radius: first ? 34 : 26),
            const SizedBox(height: 6),
            Text(entry.username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(board.formatScore(entry.score),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.accent, fontSize: 13)),
          ],
        ),
      );
    }

    return Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [place(1), place(0), place(2)],
      ),
    );
  }
}
