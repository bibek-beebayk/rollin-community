/// Display formatting shared by the rewards screens.
library;

import 'package:intl/intl.dart';

/// `1,234` or `1,234.5`.
String formatPoints(num value) => NumberFormat('#,##0.##', 'en_US').format(value);

String formatSignedPoints(num value) {
  final sign = value > 0 ? '+' : (value < 0 ? '-' : '');
  return '$sign${formatPoints(value.abs())}';
}

String formatMoney(num value) => '\$${value.toStringAsFixed(2)}';

/// `2d 4h`, `4h 12m` or `12m`.
String formatDuration(Duration d) {
  if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes}m';
}

/// `Resets in 4h 12m`, or `Ends in …` for limited-time events.
String describeTiming(String period, DateTime? resetsAt, DateTime now) {
  if (resetsAt == null) return '';
  final left = resetsAt.difference(now);
  final isEvent = period == 'event';
  if (left <= Duration.zero) return isEvent ? 'Ending soon' : 'Resetting soon';
  return '${isEvent ? 'Ends' : 'Resets'} in ${formatDuration(left)}';
}

String formatRelativeTime(DateTime time, DateTime now) {
  final diff = now.difference(time);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  return DateFormat('MMM d').format(time.toLocal());
}

/// `Today`, `Yesterday` or `Mar 4`, in the device's time zone.
String formatDayHeading(DateTime time, DateTime now) {
  final local = time.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return 'Today';
  if (day == DateTime(now.year, now.month, now.day - 1)) return 'Yesterday';
  return DateFormat('MMM d').format(local);
}
