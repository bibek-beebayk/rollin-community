import 'package:flutter/material.dart';
import 'panels.dart';

/// One independently loaded part of a page, so a slow or failed request never
/// blanks the rest. Bump [generation] to reload while keeping the old content.
class Section<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload)
      builder;
  final String name;
  final int generation;

  const Section({
    super.key,
    required this.name,
    required this.load,
    required this.builder,
    this.generation = 0,
  });

  @override
  State<Section<T>> createState() => _SectionState<T>();
}

class _SectionState<T> extends State<Section<T>> {
  late T _data;
  bool _hasData = false;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(Section<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.generation != widget.generation) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    if (_failed) setState(() => _failed = false);
    try {
      final data = await widget.load();
      if (mounted && request == _request) {
        setState(() {
          _data = data;
          _hasData = true;
        });
      }
    } catch (e) {
      debugPrint('Could not load ${widget.name}: $e');
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasData) return widget.builder(context, _data, _load);
    return Panel(
      child: _failed
          ? Row(
              children: [
                Expanded(child: Text('Unable to load ${widget.name}.')),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            )
          : const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
    );
  }
}
