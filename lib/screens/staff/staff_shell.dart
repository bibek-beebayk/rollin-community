import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/dashboard_api.dart';
import '../../services/members_api.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/station_heartbeat.dart';
import '../settings_screen.dart';
import 'home_screen.dart';
import 'members_screen.dart';
import 'requests_screen.dart';
import 'support_desk_screen.dart';

/// The staff side of the app. More tabs arrive with later phases of
/// STAFF_PARITY_TODO.md.
class StaffShell extends StatefulWidget {
  const StaffShell({super.key});

  @override
  State<StaffShell> createState() => _StaffShellState();
}

class _StaffShellState extends State<StaffShell> {
  static const _chats = 2;

  int _tab = 0;

  /// Tabs are built on first visit, then kept alive. Chats is built from the
  /// start because it sets up notifications.
  final Set<int> _visited = {0, _chats};

  void _openTab(int index) => setState(() {
        _tab = index;
        _visited.add(index);
      });

  void _refreshStations() {
    final api = context.read<AuthProvider>().apiClient;
    context.read<ChatProvider>().fetchSupportStations(api).catchError((Object e) {
      debugPrint('Could not refresh stations: $e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthProvider>().apiClient;
    final requests = RequestsApi(api);
    final support = SupportApi(api);
    final pages = [
      HomeScreen(
        dashboard: DashboardApi(api),
        requests: requests,
        support: support,
        onOpenChats: () => _openTab(_chats),
      ),
      RequestsScreen(requests: requests, support: support),
      const SupportDeskScreen(),
      MembersScreen(
        members: MembersApi(api),
        requests: requests,
        support: support,
        myId: context.read<AuthProvider>().user?.id ?? 0,
      ),
      const SettingsScreen(),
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
          backgroundColor: AppTheme.surface,
          indicatorColor: AppTheme.primary,
          selectedIndex: _tab,
          onDestinationSelected: _openTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: Colors.white),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.redeem_outlined),
              selectedIcon: Icon(Icons.redeem, color: Colors.white),
              label: 'Requests',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              selectedIcon: Icon(Icons.chat_bubble, color: Colors.white),
              label: 'Chats',
            ),
            NavigationDestination(
              icon: Icon(Icons.group_outlined),
              selectedIcon: Icon(Icons.group, color: Colors.white),
              label: 'Members',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu),
              selectedIcon: Icon(Icons.menu, color: Colors.white),
              label: 'More',
            ),
          ],
        ),
      ),
    );
  }
}
