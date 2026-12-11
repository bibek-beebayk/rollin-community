import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/room.dart';
import '../../models/support.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/notification_service.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/desk_chat_list.dart';
import '../../widgets/desk_stations.dart';
import '../../widgets/panels.dart';
import '../chat_screen.dart';

/// Where staff take stations and answer support chats.
class SupportDeskScreen extends StatefulWidget {
  /// Told how many chats are waiting each time that is loaded.
  final void Function(int waiting)? onWaiting;

  const SupportDeskScreen({super.key, this.onWaiting});

  @override
  State<SupportDeskScreen> createState() => _SupportDeskScreenState();
}

class _SupportDeskScreenState extends State<SupportDeskScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  SupportSummary _summary = const SupportSummary();
  Timer? _timer;

  late final ChatProvider _chat = context.read<ChatProvider>();
  late final AuthProvider _auth = context.read<AuthProvider>();
  late final SupportApi _support = SupportApi(_auth.apiClient);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _chat.setChatTabActive(false);
      _chat.setRouteChatOpen(false);
      await _refresh();
      await _connectNotifications();
    });
    // Waiting counts and times change without any message reaching us.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _connectNotifications() async {
    if (!mounted) return;
    await _auth.apiClient.loadTokens();
    final token = _auth.apiClient.accessToken;
    if (token != null && token.isNotEmpty) _chat.connectNotifications(token);
    // Safe to call repeatedly.
    NotificationService.initialize(_auth.apiClient);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    String? error;
    try {
      await Future.wait([
        _chat.fetchActiveChats(_auth.apiClient),
        _chat.fetchSupportStations(_auth.apiClient),
        _support.summary().then((summary) {
          _summary = summary;
          widget.onWaiting?.call(summary.waitingTotal);
        }),
      ]);
    } catch (e) {
      error = errorText(e);
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
  }

  /// Runs a station change, reports the outcome and reloads.
  Future<void> _change(Future<String> Function() action) async {
    setState(() => _busy = true);
    String message;
    try {
      message = await action();
    } catch (e) {
      message = errorText(e);
    }
    await _refresh();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result == true;
  }

  late final StationActions _actions = StationActions(
    join: (station) => _change(() async {
      await _chat.joinStation(_auth.apiClient, station.id);
      return 'You joined ${station.name}';
    }),
    leave: (station) => _change(() async {
      await _chat.leaveStation(_auth.apiClient, station.id);
      return 'You left ${station.name}';
    }),
    takeOver: (station) async {
      final holder = station.staff?.username ?? 'the current person';
      final confirmed = await _confirm(
        'Take over ${station.name}?',
        '$holder looks inactive. Their open chats on this station will be '
            'released.',
        'Take over',
      );
      if (!confirmed || !mounted) return;
      await _change(() async {
        await _support.takeOver(station.id);
        return 'You took over ${station.name}';
      });
    },
    joinAll: () => _change(() async {
      final count = await _support.joinAll();
      return count == 0
          ? 'No free stations to join'
          : 'You joined $count ${count == 1 ? 'station' : 'stations'}';
    }),
    endShift: () async {
      final confirmed = await _confirm(
        'End your shift?',
        'You will leave all your stations.',
        'End shift',
      );
      if (!confirmed || !mounted) return;
      await _change(() async {
        await _support.leaveAll();
        return 'Shift ended';
      });
    },
  );

  Future<void> _openChat(Room room) async {
    _chat.clearUnread(room.id);
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatScreen(room: room)),
    );
    if (!mounted) return;
    _chat.setRouteChatOpen(false);
    _chat.setChatTabActive(false);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final myId = context.watch<AuthProvider>().user?.id ?? 0;
    final stations = chat.supportStations;
    final onDuty = stations.any((s) => s.staff?.id == myId);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Chats'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _refresh,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              color: AppTheme.accent,
              child: DeskChatList(
                header: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_error != null)
                      Panel(
                        borderColor: Colors.redAccent,
                        child: Text('Could not refresh: $_error'),
                      ),
                    if (onDuty)
                      StationBar(
                        stations: stations,
                        summary: _summary,
                        myId: myId,
                        busy: _busy,
                        actions: _actions,
                      )
                    else
                      OffDutyView(
                        stations: stations,
                        summary: _summary,
                        myId: myId,
                        busy: _busy,
                        actions: _actions,
                      ),
                  ],
                ),
                showChats: onDuty || chat.activeChats.isNotEmpty,
                chats: chat.activeChats,
                stations: stations,
                myId: myId,
                onOpen: _openChat,
              ),
            ),
    );
  }
}
