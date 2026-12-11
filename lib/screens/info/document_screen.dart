import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../theme/app_theme.dart';
import 'info_documents.dart';

/// Guidelines, privacy policy or terms.
class DocumentScreen extends StatelessWidget {
  final InfoDocument document;

  const DocumentScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(document.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Last updated ${document.updated}',
              style: const TextStyle(
                  fontSize: 12, color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          Text(document.intro, style: const TextStyle(height: 1.5)),
          for (final (heading, paragraphs) in document.sections) ...[
            const SizedBox(height: 20),
            Text(heading,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            for (final paragraph in paragraphs) ...[
              const SizedBox(height: 8),
              Text(paragraph,
                  style: const TextStyle(
                      height: 1.5, color: AppTheme.textSecondary)),
            ],
          ],
        ],
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Rollin Community',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text(
              'Rollin Community is the home base for Hi-Rollin players: play '
              'games, earn Reward Points and XP, keep up a login streak, '
              'connect with other members, and stay on top of community posts, '
              'events and announcements.',
              style: TextStyle(height: 1.5)),
          const SizedBox(height: 12),
          const Text(
              'Questions, feedback, or need a hand with your account? Message '
              'Rollin Support from the Community tab any time.',
              style: TextStyle(height: 1.5)),
          const SizedBox(height: 20),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) => Text(
                snapshot.hasData
                    ? 'App version ${snapshot.data!.version}'
                    : '',
                style: const TextStyle(color: AppTheme.textSecondary)),
          ),
        ],
      ),
    );
  }
}
