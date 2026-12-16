import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_provider.dart';
import 'screens/login_screen.dart';
import 'theme/app_theme.dart';
import 'theme/player_theme.dart';
import 'services/notification_service.dart';
import 'services/navigation_service.dart';

// Placeholder for Dashboard (we'll create this next)
import 'screens/staff/staff_shell.dart';
import 'screens/main_screen.dart';
import 'screens/update_screen.dart';
import 'screens/username_setup_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/rewards/redeem_reward_screen.dart';
import 'services/reward_link_service.dart';
import 'widgets/celebrations.dart';

class AppDistribution {
  static const MethodChannel _channel =
      MethodChannel('com.hirollin.community/app_distribution');

  static Future<bool> shouldUseCustomUpdate() async {
    // The update is an APK download, so it only applies to Android.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final flavor = await _channel.invokeMethod<String>('getFlavor');
      final normalized = (flavor ?? '').toLowerCase().trim();
      // Play flavor: no custom update screen.
      if (normalized == 'play') return false;
      // Direct flavor (or unknown): keep custom update behavior.
      return true;
    } catch (_) {
      // Channel failure on Android: keep custom update behavior.
      return true;
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Register background message handler
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Don't block first paint on Firebase initialization.
  unawaited(_initializeFirebase());

  RewardLinkService.start();

  runApp(const StaffChatApp());
}

Future<void> _initializeFirebase() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('Firebase init failed during startup: $e');
  }
}

class StaffChatApp extends StatelessWidget {
  const StaffChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(
          create: (_) => ChatProvider(),
        ), // Added this line
      ],
      // Players get the website's look; set here so pushed pages share it.
      child: Builder(
        builder: (context) {
          final isPlayer = context.select<AuthProvider, bool>(
              (auth) => auth.user?.isPlayer ?? false);
          return MaterialApp(
            navigatorKey: NavigationService.navigatorKey,
            title: 'Staff Chat',
            debugShowCheckedModeBanner: false,
            theme: isPlayer ? playerTheme() : AppTheme.theme,
            home: const AuthWrapper(),
          );
        },
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  /// Tab to open for players and agents, e.g. when launched from a notification.
  final MainTab initialTab;

  const AuthWrapper({super.key, this.initialTab = MainTab.home});

  static final Future<bool> _shouldUseCustomUpdateFuture =
      AppDistribution.shouldUseCustomUpdate();

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    if (authProvider.isInitializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return FutureBuilder<bool>(
      future: _shouldUseCustomUpdateFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        final useCustomUpdate = snapshot.data ?? true;
        if (useCustomUpdate && authProvider.needsUpdate) {
          return const UpdateScreen();
        }

        if (authProvider.isAuthenticated) {
          if (authProvider.isStaff) {
            return const StaffShell();
          }
          final user = authProvider.user!;
          if (!user.isPlayer) {
            return MainScreen(initialTab: initialTab);
          }
          if (user.needsUsernameSetup) {
            return const UsernameSetupScreen();
          }
          return OnboardingGate(
            key: ValueKey(user.id),
            child: RewardLinkListener(
              child: CelebrationHost(
                userId: user.id,
                child: MainScreen(initialTab: initialTab),
              ),
            ),
          );
        }

        return const LoginScreen();
      },
    );
  }
}
