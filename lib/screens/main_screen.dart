import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../theme/app_theme.dart';
import '../providers/chat_provider.dart';
import '../providers/auth_provider.dart';
import 'home_screen.dart';
import 'home/player_home_screen.dart';
import 'post_feed_screen.dart';
import 'posts/posts_screen.dart';
import 'chat/player_chat_tab.dart';
import 'support_chat_tab.dart';
import 'agent_chat_hub_tab.dart';
import 'settings_screen.dart';
import 'games_screen.dart';
import 'profile_screen.dart';

enum MainTab { home, games, posts, chat, profile, settings }

class MainScreen extends StatefulWidget {
  final MainTab initialTab;

  const MainScreen({super.key, this.initialTab = MainTab.home});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  MainTab _currentTab = MainTab.home;
  bool _chatInitialized = false;
  bool _chatTabLoaded = false;

  @override
  void initState() {
    super.initState();
    _currentTab = widget.initialTab;
    if (_currentTab == MainTab.chat) {
      _chatTabLoaded = true;
    }
    WidgetsBinding.instance.addObserver(this);
    _initChatData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onAppResumed();
      _refreshUnreadCounts();
    }
  }

  Future<void> _onAppResumed() async {
    final authProvider = context.read<AuthProvider>();
    final chatProvider = context.read<ChatProvider>();
    await authProvider.apiClient.loadTokens();
    final token = authProvider.apiClient.accessToken;
    if (token != null && token.isNotEmpty) {
      chatProvider.handleAppResumed(token);
    }
  }

  Future<void> _initChatData() async {
    if (_chatInitialized) return;
    _chatInitialized = true;

    // Ensure tokens are loaded before trying to fetch chats/connect notifications.
    final authProvider = context.read<AuthProvider>();
    final chatProvider = context.read<ChatProvider>();

    try {
      await authProvider.apiClient.loadTokens();
      await chatProvider.fetchActiveChats(authProvider.apiClient);
      chatProvider.setChatTabActive(_currentTab == MainTab.chat);

      final token = authProvider.apiClient.accessToken;
      if (token != null && token.isNotEmpty) {
        chatProvider.connectNotifications(token);
      } else {
        debugPrint('MainScreen: access token unavailable for notification WS');
      }
    } catch (e) {
      debugPrint('MainScreen: Failed to initialize chat data: $e');
    }
  }

  Future<void> _refreshUnreadCounts() async {
    final authProvider = context.read<AuthProvider>();
    final chatProvider = context.read<ChatProvider>();
    try {
      await chatProvider.fetchActiveChats(authProvider.apiClient);
    } catch (e) {
      debugPrint('MainScreen: Failed to refresh unread counts: $e');
    }
  }

  Widget _buildChatTabIcon({
    required IconData icon,
    required int unreadCount,
  }) {
    final showBadge = unreadCount > 0;
    final badgeText = unreadCount > 99 ? '99+' : unreadCount.toString();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: 20),
        if (showBadge)
          Positioned(
            right: -10,
            top: -8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _handleNavTap(MainTab tab, ChatProvider chatProvider) {
    if (tab == MainTab.chat && !_chatTabLoaded) {
      _chatTabLoaded = true;
    }
    setState(() {
      _currentTab = tab;
    });
    chatProvider.setChatTabActive(tab == MainTab.chat);
    if (tab == MainTab.home) {
      _refreshUnreadCounts();
    }
    if (tab == MainTab.chat) {
      // User entered Chat tab: keep unread counts for other conversations.
      // Only the currently opened room should be acknowledged as read.
      final userId = context.read<AuthProvider>().user?.id;
      final roomId = chatProvider.currentRoomId;
      if (userId != null && roomId != null) {
        unawaited(
          chatProvider.fetchMessages(roomId).then((_) {
            chatProvider.acknowledgeRoomAsRead(roomId, userId);
          }),
        );
      }
    }
  }

  Widget _buildNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    int unreadCount = 0,
  }) {
    final color = selected ? Colors.white : Colors.white60;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  height: 2,
                  width: selected ? 18 : 0,
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                IconTheme.merge(
                  data: IconThemeData(color: color),
                  child: _buildChatTabIcon(
                    icon: selected ? activeIcon : icon,
                    unreadCount: unreadCount,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Players get the same five tabs as the website; agents keep their four.
  List<MainTab> _tabsFor(bool isPlayer) => isPlayer
      ? const [
          MainTab.home,
          MainTab.games,
          MainTab.posts,
          MainTab.chat,
          MainTab.profile,
        ]
      : const [MainTab.home, MainTab.posts, MainTab.chat, MainTab.settings];

  Widget _buildTabBody(MainTab tab, bool useChatHub, bool isPlayer) {
    switch (tab) {
      case MainTab.home:
        if (!isPlayer) return const HomeScreen();
        return PlayerHomeScreen(
          onOpenTab: (tab) => _handleNavTap(tab, context.read<ChatProvider>()),
        );
      case MainTab.games:
        return GamesScreen(
          onContactSupport: () =>
              _handleNavTap(MainTab.chat, context.read<ChatProvider>()),
        );
      case MainTab.posts:
        return isPlayer ? const PostsScreen() : const PostFeedScreen();
      case MainTab.chat:
        if (!_chatTabLoaded) return const SizedBox.shrink();
        if (isPlayer) return const PlayerChatTab();
        return useChatHub ? const AgentChatHubTab() : const SupportChatTab();
      case MainTab.profile:
        return const ProfileScreen();
      case MainTab.settings:
        return const SettingsScreen();
    }
  }

  Widget _navItemFor(MainTab tab, bool isPlayer, ChatProvider chatProvider,
      int unreadCount) {
    final (icon, activeIcon, label) = switch (tab) {
      MainTab.home => (Icons.home_outlined, Icons.home, 'Home'),
      MainTab.games => (
          Icons.sports_esports_outlined,
          Icons.sports_esports,
          'Games'
        ),
      MainTab.posts => (Icons.article_outlined, Icons.article, 'Posts'),
      MainTab.chat => (
          Icons.chat_bubble_outline,
          Icons.chat_bubble,
          isPlayer ? 'Community' : 'Chats'
        ),
      MainTab.profile => (Icons.person_outline, Icons.person, 'Profile'),
      MainTab.settings => (Icons.settings_outlined, Icons.settings, 'Settings'),
    };
    return _buildNavItem(
      icon: icon,
      activeIcon: activeIcon,
      label: label,
      selected: _currentTab == tab,
      unreadCount: tab == MainTab.chat ? unreadCount : 0,
      onTap: () => _handleNavTap(tab, chatProvider),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.user;
    final isPlayer = user?.isPlayer ?? false;
    final useChatHubForUser = (user?.isAgent ?? false) || isPlayer;
    final tabs = _tabsFor(isPlayer);
    final index = tabs.indexOf(_currentTab);
    return Scaffold(
      body: IndexedStack(
        index: index < 0 ? 0 : index,
        children: [
          for (final tab in tabs)
            _buildTabBody(tab, useChatHubForUser, isPlayer),
        ],
      ),
      bottomNavigationBar: Consumer<ChatProvider>(
        builder: (context, chatProvider, child) {
          final int totalUnreadCount = chatProvider.activeChats
              .fold<int>(0, (sum, room) => sum + room.unreadCount);
          final int unreadCountForBadge =
              _currentTab == MainTab.chat ? 0 : totalUnreadCount;

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surface
                      .withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    for (final tab in tabs)
                      _navItemFor(
                          tab, isPlayer, chatProvider, unreadCountForBadge),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
