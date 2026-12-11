import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/content_api.dart';
import '../../services/insights_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../info/document_screen.dart';
import '../info/faq_screen.dart';
import '../info/info_documents.dart';
import '../settings_screen.dart';
import 'activity_log_screen.dart';
import 'analytics_screen.dart';
import 'announcements_manage_screen.dart';
import 'faqs_manage_screen.dart';
import 'moderation_screen.dart';

/// Staff tools first, then your account and the help pages.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final api = auth.apiClient;
    final name = user?.username ?? '';

    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));

    final tools = [
      (
        Icons.bar_chart,
        'Analytics',
        'Traffic and payouts',
        () => AnalyticsScreen(insights: InsightsApi(api)) as Widget,
      ),
      (
        Icons.history,
        'Activity log',
        'What staff did',
        () => ActivityLogScreen(insights: InsightsApi(api)) as Widget,
      ),
      (
        Icons.shield_outlined,
        'Moderation',
        'Hide or pin posts',
        () => ModerationScreen(content: ContentApi(api), myId: user?.id ?? 0)
            as Widget,
      ),
      (
        Icons.campaign_outlined,
        'Announcements',
        'Write and schedule',
        () => AnnouncementsManageScreen(content: ContentApi(api)) as Widget,
      ),
      (
        Icons.quiz_outlined,
        'FAQs',
        'Edit help answers',
        () => FaqsManageScreen(content: ContentApi(api)) as Widget,
      ),
    ];

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Panel(
            onTap: () => open(const SettingsScreen()),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppTheme.primary,
                  child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      const Text('Photo, email and password',
                          style:
                              TextStyle(fontSize: 13, color: Colors.white60)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.white60),
              ],
            ),
          ),
          const SmallTitle('Staff tools'),
          for (var i = 0; i < tools.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + 2; j++) ...[
                      if (j > i) const SizedBox(width: 10),
                      Expanded(
                        child: j < tools.length
                            ? _Tool(
                                icon: tools[j].$1,
                                name: tools[j].$2,
                                note: tools[j].$3,
                                onTap: () => open(tools[j].$4()),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: const Text('Help and FAQ'),
                  onTap: () => open(FaqScreen(api: api)),
                ),
                const Divider(height: 1, color: Color(0xFF2C2B40)),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('About, privacy and terms'),
                  onTap: () => open(const _LegalScreen()),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => confirmLogout(context),
            style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFF9C9C),
                minimumSize: const Size.fromHeight(44)),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final String name;
  final String note;
  final VoidCallback onTap;

  const _Tool({
    required this.icon,
    required this.name,
    required this.note,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: AppTheme.primaryLight),
                const SizedBox(height: 14),
                Text(name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(note,
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white60)),
              ],
            ),
          ),
        ),
      );
}

class _LegalScreen extends StatelessWidget {
  const _LegalScreen();

  @override
  Widget build(BuildContext context) {
    final pages = <(String, Widget)>[
      ('About', const AboutScreen()),
      (
        'Community Guidelines',
        const DocumentScreen(document: communityGuidelines)
      ),
      ('Privacy Policy', const DocumentScreen(document: privacyPolicy)),
      ('Terms of Service', const DocumentScreen(document: termsOfService)),
    ];
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final (title, page) in pages)
            Panel(
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => page)),
              child: Text(title),
            ),
        ],
      ),
    );
  }
}
