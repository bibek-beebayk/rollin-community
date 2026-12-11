import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/player_theme.dart';

/// A rounded card on the dark background.
class Panel extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? borderColor;
  final EdgeInsets padding;

  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.borderColor,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).extension<PanelStyle>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: style?.color ?? AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style?.radius ?? 16),
          side: BorderSide(
              color: borderColor ??
                  style?.border ??
                  Colors.white.withValues(alpha: 0.06)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: double.infinity,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;

  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Text(text,
            style: Theme.of(context).extension<PanelStyle>() != null
                ? displayStyle(context, 18)
                : const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      );
}

/// A quiet heading above a group of cards.
class SmallTitle extends StatelessWidget {
  final String text;

  const SmallTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white70)),
      );
}

class ProgressBar extends StatelessWidget {
  /// 0 to 1.
  final double value;
  final Color color;

  const ProgressBar(this.value, {super.key, this.color = AppTheme.accent});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: value.isFinite ? value.clamp(0.0, 1.0) : 0,
          minHeight: 8,
          color: color,
          backgroundColor: Colors.white.withValues(alpha: 0.08),
        ),
      );
}

/// Loads data, showing a spinner, an error with Retry, or the content.
/// Pull down to refresh.
class AsyncView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final List<Widget> Function(
      BuildContext context, T data, Future<void> Function() reload) builder;

  const AsyncView({super.key, required this.load, required this.builder});

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final request = ++_request;
    if (_error != null) setState(() => _error = null);
    try {
      final data = await widget.load();
      if (mounted && request == _request) setState(() => _data = data);
    } catch (e) {
      if (mounted && request == _request) {
        setState(() => _error = errorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: widget.builder(context, data, _reload),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _reload, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

String errorText(Object error) =>
    error.toString().replaceFirst('Exception: ', '');
