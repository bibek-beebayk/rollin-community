import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/requests_api.dart';
import '../../services/support_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/station_heartbeat.dart';
import '../settings_screen.dart';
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
  /// The app opens on Chats.
  int _tab = 1;

  /// Tabs are built on first visit, then kept alive.
  final Set<int> _visited = {1};

  void _refreshStations() {
    final api = context.read<AuthProvider>().apiClient;
    context.read<ChatProvider>().fetchSupportStations(api).catchError((Object e) {
      debugPrint('Could not refresh stations: $e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthProvider>().apiClient;
    final pages = [
      RequestsScreen(requests: RequestsApi(api), support: SupportApi(api)),
      const SupportDeskScreen(),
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
          onDestinationSelected: (index) => setState(() {
            _tab = index;
            _visited.add(index);
          }),
          destinations: const [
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
