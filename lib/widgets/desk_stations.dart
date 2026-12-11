import 'package:flutter/material.dart';
import '../models/room.dart';
import '../models/support.dart';
import '../theme/app_theme.dart';
import '../utils/desk_sort.dart';
import 'panels.dart';

/// What the support desk can do with stations.
class StationActions {
  final void Function(Room station) join;
  final void Function(Room station) leave;
  final void Function(Room station) takeOver;
  final VoidCallback joinAll;
  final VoidCallback endShift;

  const StationActions({
    required this.join,
    required this.leave,
    required this.takeOver,
    required this.joinAll,
    required this.endShift,
  });
}

/// One station: who holds it, how many are waiting, and what you can do.
class StationRow extends StatelessWidget {
  final Room station;
  final int myId;
  final bool busy;
  final StationActions actions;

  const StationRow({
    super.key,
    required this.station,
    required this.myId,
    required this.busy,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final holder = station.staff;
    final isMine = holder?.id == myId;
    final waiting = station.waitingChats;
    final since = station.staffSince == null
        ? ''
        : ' · ${shortAge(station.staffSince!)}';

    final String status;
    final Color dot;
    Widget? action;
    if (isMine) {
      status = 'You$since';
      dot = Colors.greenAccent;
      action = TextButton(
        onPressed: busy ? null : () => actions.leave(station),
        style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
        child: const Text('Leave'),
      );
    } else if (holder == null) {
      status = waiting > 0 ? 'Nobody on duty' : 'Free';
      dot = waiting > 0 ? AppTheme.accent : Colors.white38;
      action = TextButton(
        onPressed: busy ? null : () => actions.join(station),
        style: TextButton.styleFrom(foregroundColor: Colors.greenAccent),
        child: const Text('Join'),
      );
    } else if (station.isInactive) {
      final idle = station.staffLastSeen == null
          ? ''
          : ' ${shortAge(station.staffLastSeen!)}';
      status = '${holder.username} · inactive$idle';
      dot = Colors.white38;
      action = TextButton(
        onPressed: busy ? null : () => actions.takeOver(station),
        style: TextButton.styleFrom(foregroundColor: AppTheme.accent),
        child: const Text('Take over'),
      );
    } else {
      status = '${holder.username}$since';
      dot = Colors.white38;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.circle, size: 10, color: dot),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(station.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  '$status · $waiting waiting',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }
}

/// Shown while you hold at least one station. Collapsed to one line until
/// tapped.
class StationBar extends StatefulWidget {
  final List<Room> stations;
  final SupportSummary summary;
  final int myId;
  final bool busy;
  final StationActions actions;

  const StationBar({
    super.key,
    required this.stations,
    required this.summary,
    required this.myId,
    required this.busy,
    required this.actions,
  });

  @override
  State<StationBar> createState() => _StationBarState();
}

class _StationBarState extends State<StationBar> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final mine =
        widget.stations.where((s) => s.staff?.id == widget.myId).toList();
    final waiting = mine.fold<int>(0, (sum, s) => sum + s.waitingChats);
    final uncovered = widget.stations
        .where((s) => s.staff == null && s.waitingChats > 0)
        .toList();
    final unrouted = widget.summary.unroutedCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: const Color(0xFF1F3A30),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.circle, size: 8, color: Colors.greenAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'On duty · ${mine.length} '
                      '${mine.length == 1 ? 'station' : 'stations'} · '
                      '$waiting waiting',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF8CF0BC)),
                    ),
                  ),
                  Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                      color: const Color(0xFF8CF0BC)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_expanded)
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Column(
              children: [
                for (final station in widget.stations)
                  StationRow(
                    station: station,
                    myId: widget.myId,
                    busy: widget.busy,
                    actions: widget.actions,
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: widget.busy ? null : widget.actions.endShift,
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('End shift'),
                    style:
                        TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  ),
                ),
              ],
            ),
          ),
        for (final station in uncovered)
          _Alert(
            text: '${station.name} has ${station.waitingChats} waiting '
                'and nobody on it.',
            button: 'Join',
            onPressed:
                widget.busy ? null : () => widget.actions.join(station),
          ),
        if (unrouted > 0)
          _Alert(
            text: '$unrouted ${unrouted == 1 ? 'chat has' : 'chats have'} '
                'no station yet',
            // Joining a matching station picks them up.
            button: _expanded ? null : 'Join a station',
            onPressed: () => setState(() => _expanded = true),
          ),
      ],
    );
  }
}

class _Alert extends StatelessWidget {
  final String text;
  final String? button;
  final VoidCallback? onPressed;

  const _Alert({required this.text, this.button, this.onPressed});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: const Color(0xFF332B14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 13, color: Color(0xFFFFE680))),
            ),
            if (button != null)
              TextButton(
                onPressed: onPressed,
                style: TextButton.styleFrom(foregroundColor: AppTheme.accent),
                child: Text(button!),
              ),
          ],
        ),
      );
}

/// Shown while you hold no station.
class OffDutyView extends StatelessWidget {
  final List<Room> stations;
  final SupportSummary summary;
  final int myId;
  final bool busy;
  final StationActions actions;

  const OffDutyView({
    super.key,
    required this.stations,
    required this.summary,
    required this.myId,
    required this.busy,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final free = stations.where((s) => s.staff == null).length;
    final waiting = summary.waitingTotal;
    final unrouted = summary.unroutedCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('You are off duty',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                waiting > 0
                    ? '$waiting ${waiting == 1 ? 'chat is' : 'chats are'} '
                        'waiting for a reply. Start your shift to receive them.'
                    : 'Start your shift to receive player chats.',
                style: const TextStyle(color: Colors.white70),
              ),
              if (unrouted > 0) ...[
                const SizedBox(height: 6),
                Text(
                  '$unrouted ${unrouted == 1 ? 'chat has' : 'chats have'} no '
                  'station yet.',
                  style: const TextStyle(color: AppTheme.accent),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy || free == 0 ? null : actions.joinAll,
                  child: Text(free == 0
                      ? 'All stations are covered'
                      : 'Start shift ($free free '
                          '${free == 1 ? 'station' : 'stations'})'),
                ),
              ),
            ],
          ),
        ),
        if (stations.isNotEmpty)
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            child: Column(
              children: [
                for (final station in stations)
                  StationRow(
                    station: station,
                    myId: myId,
                    busy: busy,
                    actions: actions,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
