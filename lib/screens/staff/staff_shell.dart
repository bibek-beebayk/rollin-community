import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/content_api.dart';
import '../../services/dashboard_api.dart';
import '../../services/insights_api.dart';
import '../../services/members_api.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/station_heartbeat.dart';
import 'analytics_screen.dart';
import 'announcements_manage_screen.dart';
import 'home_screen.dart';
import 'members_screen.dart';
import 'more_screen.dart';
import 'requests_screen.dart';
import 'support_desk_screen.dart';

/// The staff side of the app.
class StaffShell extends StatefulWidget {
  const StaffShell({super.key});

  @override
  State<StaffShell> createState() => _StaffShellState();
}

class _StaffShellState extends State<StaffShell> {
  static const _chats = 1;
  static const _members = 3;

  int _tab = 0;

  /// Chats waiting for a reply, shown on the Chats tab.
  int _waiting = 0;

  /// Tabs are built on first visit, then kept alive. Chats is built from the
  /// start because it sets up notifications.
  final Set<int> _visited = {0, _chats};

  void _openTab(int index) => setState(() {
        _tab = index;
        _visited.add(index);
      });

  void _setWaiting(int waiting) {
    if (waiting != _waiting && mounted) setState(() => _waiting = waiting);
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  void _refreshStations() {
    final api = context.read<AuthProvider>().apiClient;
    context.read<ChatProvider>().fetchSupportStations(api).catchError((Object e) {
      debugPrint('Could not refresh stations: $e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthProvider>().apiClient;
    final user = context.read<AuthProvider>().user;
    final myId = user?.id ?? 0;
    final onDuty = context.select<ChatProvider, bool>(
        (chat) => chat.supportStations.any((s) => s.staff?.id == myId));
    final requests = RequestsApi(api);
    final support = SupportApi(api);
    final pages = [
      HomeScreen(
        dashboard: DashboardApi(api),
        requests: requests,
        support: support,
        username: user?.username ?? '',
        onDuty: onDuty,
        onWaiting: _setWaiting,
        onOpenChats: () => _openTab(_chats),
        onFindMember: () => _openTab(_members),
        onAnnounce: () =>
            _push(AnnouncementsManageScreen(content: ContentApi(api))),
        onAnalytics: () => _push(AnalyticsScreen(insights: InsightsApi(api))),
      ),
      SupportDeskScreen(onWaiting: _setWaiting),
      RequestsScreen(requests: requests, support: support),
      MembersScreen(
        members: MembersApi(api),
        requests: requests,
        support: support,
        myId: myId,
      ),
      const MoreScreen(),
    ];
    return StationHeartbeat(
      api: api,
      onResume: _refreshStations,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        body: IndexedStack(
          index: _tab,
          children: [
            for (var i = 0; i < pages.length; i++)
              _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: const Color(0xFF1A1A28),
          indicatorColor: AppTheme.primary,
          selectedIndex: _tab,
          onDestinationSelected: _openTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: Colors.white),
              label: 'Home',
            ),
            NavigationDestination(
              icon: _badged(const Icon(Icons.chat_bubble_outline)),
              selectedIcon: _badged(
                  const Icon(Icons.chat_bubble, color: Colors.white)),
              label: 'Chats',
            ),
            const NavigationDestination(
              icon: Icon(Icons.redeem_outlined),
              selectedIcon: Icon(Icons.redeem, color: Colors.white),
              label: 'Requests',
            ),
            const NavigationDestination(
              icon: Icon(Icons.group_outlined),
              selectedIcon: Icon(Icons.group, color: Colors.white),
              label: 'Members',
            ),
            const NavigationDestination(
              icon: Icon(Icons.menu),
              selectedIcon: Icon(Icons.menu, color: Colors.white),
              label: 'More',
            ),
          ],
        ),
      ),
    );
  }

  Widget _badged(Widget icon) => Badge(
        isLabelVisible: _waiting > 0,
        backgroundColor: AppTheme.accent,
        textColor: const Color(0xFF16121F),
        label: Text(_waiting > 99 ? '99+' : '$_waiting'),
        child: icon,
      );
}
