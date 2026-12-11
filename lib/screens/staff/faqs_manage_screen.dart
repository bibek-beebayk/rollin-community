import 'package:flutter/material.dart';
import '../../models/content.dart';
import '../../services/content_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/panels.dart';
import '../../widgets/staff_dialogs.dart';

/// Add, edit and delete FAQs.
class FaqsManageScreen extends StatefulWidget {
  final ContentApi content;

  const FaqsManageScreen({super.key, required this.content});

  @override
  State<FaqsManageScreen> createState() => _FaqsManageScreenState();
}

class _FaqsManageScreenState extends State<FaqsManageScreen> {
  List<StaffFaq>? _items;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.content.faqs();
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _edit([StaffFaq? faq]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FaqEditorScreen(content: widget.content, faq: faq),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(StaffFaq faq) async {
    final ok = await confirmAction(
      context,
      title: 'Delete FAQ?',
      message: '"${faq.question}" will be removed for good.',
      button: 'Delete',
      danger: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.content.deleteFaq(faq.id);
      messenger.showSnackBar(const SnackBar(content: Text('Deleted')));
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final query = _search.trim().toLowerCase();
    final shown = (items ?? const <StaffFaq>[])
        .where((f) =>
            query.isEmpty ||
            '${f.question} ${f.text}'.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Manage FAQs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      body: items == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        TextButton(
                            onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.accent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  TextField(
                    onChanged: (value) => setState(() => _search = value),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search FAQs',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (shown.isEmpty) const Panel(child: Text('No FAQs here.')),
                  for (final faq in shown)
                    Panel(
                      onTap: () => _edit(faq),
                      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(faq.question,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    faqCategories[faq.category] ??
                                        faq.category,
                                    audiences[faq.audience] ?? faq.audience,
                                    if (faq.isFeatured) 'Featured',
                                    if (!faq.isPublished) 'Hidden',
                                  ].join(' · '),
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.white60),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent),
                            tooltip: 'Delete',
                            onPressed: () => _delete(faq),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Writes a new FAQ, or edits [faq]. Pops `true` once saved.
class FaqEditorScreen extends StatefulWidget {
  final ContentApi content;
  final StaffFaq? faq;

  const FaqEditorScreen({super.key, required this.content, this.faq});

  @override
  State<FaqEditorScreen> createState() => _FaqEditorScreenState();
}

class _FaqEditorScreenState extends State<FaqEditorScreen> {
  late final StaffFaq? _old = widget.faq;
  late final _question = TextEditingController(text: _old?.question);
  late final _answer = TextEditingController(text: _old?.text);
  late final _order =
      TextEditingController(text: '${_old?.sortOrder ?? 0}');
  late String _category = _old?.category ?? 'general';
  late String _audience = _old?.audience ?? 'all';
  late bool _featured = _old?.isFeatured ?? false;
  late bool _published = _old?.isPublished ?? true;
  bool _saving = false;

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    _order.dispose();
    super.dispose();
  }

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save() async {
    final question = _question.text.trim();
    final answer = _answer.text.trim();
    if (question.isEmpty || answer.isEmpty) {
      return _say('Add both a question and an answer.');
    }
    final order = int.tryParse(_order.text.trim());
    if (order == null || order < 0) {
      return _say('Order must be 0 or a higher number.');
    }
    final old = _old;
    setState(() => _saving = true);
    try {
      await widget.content.saveFaq(id: old?.id, fields: {
        'question': question,
        // Unchanged text keeps the formatting it was written with.
        if (old == null || answer != old.text) 'answer': textToHtml(answer),
        'category': _category,
        'audience': _audience,
        'sort_order': order,
        'is_featured': _featured,
        'is_published': _published,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _say(errorText(e));
    }
  }

  Widget _choice(String label, String value, Map<String, String> options,
          ValueChanged<String> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: value,
          dropdownColor: AppTheme.surface,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final option in options.entries)
              DropdownMenuItem(value: option.key, child: Text(option.value)),
          ],
          onChanged: (picked) {
            if (picked != null) setState(() => onChanged(picked));
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final old = _old;
    final formatted = old != null && old.answer.contains('<');
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(old == null ? 'New FAQ' : 'Edit FAQ')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: _question,
            maxLength: 260,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Question'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _answer,
            minLines: 4,
            maxLines: 12,
            decoration: InputDecoration(
              labelText: 'Answer',
              alignLabelWithHint: true,
              helperText: formatted
                  ? 'Changing this text removes its formatting.'
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          _choice('Category', _category, faqCategories, (v) => _category = v),
          _choice('Audience', _audience, audiences, (v) => _audience = v),
          TextField(
            controller: _order,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Order', helperText: 'Lower numbers show first'),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Featured'),
            value: _featured,
            onChanged: (v) => setState(() => _featured = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Published'),
            value: _published,
            onChanged: (v) => setState(() => _published = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving...' : 'Save FAQ'),
          ),
        ],
      ),
    );
  }
}
