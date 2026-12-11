import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/insights.dart';

/// Checked for contrast against the card background.
const chartColor = Color(0xFF9B6DD7);

/// One bar per day. Tap or drag to read a day's value.
class DailyBars extends StatefulWidget {
  final List<DayValue> days;
  final String Function(double value) format;

  const DailyBars({super.key, required this.days, required this.format});

  @override
  State<DailyBars> createState() => _DailyBarsState();
}

class _DailyBarsState extends State<DailyBars> {
  int? _selected;

  @override
  void didUpdateWidget(DailyBars old) {
    super.didUpdateWidget(old);
    if (old.days != widget.days) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    if (days.isEmpty) return const Text('No data in this range.');
    final date = DateFormat('MMM d');
    final peak = days.map((d) => d.value).reduce(math.max);
    final selected = _selected;
    const faint = TextStyle(fontSize: 11, color: Colors.white54);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          selected == null
              ? 'Highest day: ${widget.format(peak)}'
              : '${date.format(days[selected].date)}: '
                  '${widget.format(days[selected].value)}',
          style: const TextStyle(fontSize: 13, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            void select(Offset position) {
              final index =
                  (position.dx / constraints.maxWidth * days.length).floor();
              setState(
                  () => _selected = index.clamp(0, days.length - 1));
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => select(details.localPosition),
              onHorizontalDragUpdate: (details) =>
                  select(details.localPosition),
              child: CustomPaint(
                size: Size(constraints.maxWidth, 120),
                painter: _BarsPainter(
                    [for (final d in days) d.value], peak, selected),
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(date.format(days.first.date), style: faint),
            Text(date.format(days.last.date), style: faint),
          ],
        ),
      ],
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<double> values;
  final double peak;
  final int? selected;

  const _BarsPainter(this.values, this.peak, this.selected);

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / values.length;
    // A 2px gap, dropped when the bars are too thin to spare it.
    final width = math.min(24.0, slot > 4 ? slot - 2 : slot);
    final radius = Radius.circular(math.min(4, width / 2));
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0 || peak <= 0) continue;
      final height = math.max(2.0, values[i] / peak * size.height);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(
              i * slot + (slot - width) / 2, size.height - height, width, height),
          topLeft: radius,
          topRight: radius,
        ),
        Paint()..color = i == selected ? Colors.white : chartColor,
      );
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()..color = Colors.white24,
    );
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.values != values || old.selected != selected;
}

/// Labelled horizontal bars with the number beside each.
class RankedBars extends StatelessWidget {
  final List<Bucket> rows;

  /// The value that fills the whole width. Defaults to the largest row.
  final int? full;

  /// Adds each row's share of [full].
  final bool showPercent;

  const RankedBars(this.rows, {super.key, this.full, this.showPercent = false});

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Text('Nothing yet.',
          style: TextStyle(color: Colors.white60));
    }
    final largest =
        full ?? rows.map((r) => r.count).reduce(math.max);
    final number = NumberFormat.decimalPattern();
    return Column(
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(row.label,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 12),
                    Text(showPercent && largest > 0
                        ? '${number.format(row.count)} '
                            '(${math.min(100, (row.count / largest * 100).round())}%)'
                        : number.format(row.count)),
                  ],
                ),
                const SizedBox(height: 4),
                FractionallySizedBox(
                  widthFactor: largest > 0
                      ? (row.count / largest).clamp(0.0, 1.0)
                      : 0,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: chartColor,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
