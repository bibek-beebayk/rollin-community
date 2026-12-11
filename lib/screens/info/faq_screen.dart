import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../models/info.dart';
import '../../services/info_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';

const _categories = {
  'all': 'All',
  'general': 'General',
  'account': 'Account',
  'community': 'Community',
  'rewards': 'Rewards',
  'events': 'Events',
  'security': 'Security',
  'technical': 'Technical',
};

class FaqScreen extends StatefulWidget {
  final ApiClient api;

  const FaqScreen({super.key, required this.api});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  String _category = 'all';
  String _query = '';

  bool _matches(Faq faq) {
    if (_category != 'all' && faq.category != _category) return false;
    final text = '${faq.question} ${faq.answer}'.toLowerCase();
    return text.contains(_query.trim().toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('FAQ')),
      body: AsyncView<List<Faq>>(
        load: InfoApi(widget.api).faqs,
        builder: (context, all, _) {
          final shown = all.where(_matches).toList();
          final browsing = _category == 'all' && _query.trim().isEmpty;
          final featured =
              browsing ? shown.where((f) => f.isFeatured).toList() : <Faq>[];
          final others = shown.where((f) => !featured.contains(f)).toList();
          return [
            TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search questions'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final entry in _categories.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _category == entry.key,
                    onSelected: (_) => setState(() => _category = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child:
                    Text('No questions found.', textAlign: TextAlign.center),
              ),
            if (featured.isNotEmpty) ...[
              const SectionTitle('Featured'),
              for (final faq in featured) _question(faq),
              if (others.isNotEmpty) const SectionTitle('More questions'),
            ],
            for (final faq in others) _question(faq),
          ];
        },
      ),
    );
  }

  Widget _question(Faq faq) => Panel(
        key: ValueKey(faq.id),
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          shape: const Border(),
          title: Text(faq.question),
          subtitle: faq.categoryLabel.isEmpty
              ? null
              : Text(faq.categoryLabel,
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.textSecondary)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text(faq.answer, style: const TextStyle(height: 1.5))],
        ),
      );
}
