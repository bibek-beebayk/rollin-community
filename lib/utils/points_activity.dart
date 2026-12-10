/// Filtering and grouping of the points ledger, as on the website.
library;

import '../models/points.dart';

enum ActivityFilter {
  all('All'),
  earned('Earned'),
  spent('Spent'),
  redemptions('Redemptions');

  final String label;
  const ActivityFilter(this.label);

  bool matches(PointsLedgerEntry entry) {
    final isRedemption = entry.entryType.startsWith('redemption');
    return switch (this) {
      ActivityFilter.all => true,
      ActivityFilter.earned => entry.delta > 0,
      ActivityFilter.spent => entry.delta < 0 && !isRedemption,
      ActivityFilter.redemptions => isRedemption,
    };
  }
}

const _gameNames = {
  'plinko': 'Plinko',
  'slots': 'Rollin 3x3',
  'rocket': 'Rollin Rocket',
  'hilo': 'Rollin Hi-Lo',
};

String entryLabel(PointsLedgerEntry entry) {
  switch (entry.entryType) {
    case 'game_round':
      return _gameNames[entry.game] ?? 'Game Round';
    case 'earn_action':
      final slug = entry.actionSlug ?? '';
      if (slug.isEmpty) return entry.actionLabel ?? 'Activity Reward';
      return slug
          .split('_')
          .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
          .join(' ');
    case 'redemption_hold':
      return 'Redemption Requested';
    case 'redemption_refund':
      return 'Redemption Refunded';
    case 'redemption_finalize':
      return 'Redemption Completed';
    case 'admin_adjustment':
      return 'Admin Adjustment';
    default:
      return entry.entryType.replaceAll('_', ' ');
  }
}

String entryEmoji(PointsLedgerEntry entry) {
  if (entry.entryType == 'game_round') {
    return switch (entry.game) {
      'slots' => '🎰',
      'rocket' => '🚀',
      'hilo' => '🃏',
      _ => '🎮',
    };
  }
  if (entry.entryType.startsWith('redemption')) return '🎁';
  if (entry.entryType == 'admin_adjustment') return '⚙️';
  return '⭐';
}

/// One row of activity: a single entry, or a run of rounds of the same game.
class ActivityRow {
  final List<PointsLedgerEntry> entries;

  const ActivityRow(this.entries);

  PointsLedgerEntry get first => entries.first;
  bool get isRun => entries.length > 1;
  double get delta => entries.fold(0, (sum, e) => sum + e.delta);
}

/// Collapses three or more consecutive rounds of one game, on the same day,
/// into a single row. [entries] are newest first.
List<ActivityRow> groupRounds(List<PointsLedgerEntry> entries) {
  bool sameRun(PointsLedgerEntry a, PointsLedgerEntry b) {
    final x = a.createdAt?.toLocal();
    final y = b.createdAt?.toLocal();
    return b.entryType == 'game_round' &&
        a.game == b.game &&
        x?.year == y?.year &&
        x?.month == y?.month &&
        x?.day == y?.day;
  }

  final rows = <ActivityRow>[];
  var i = 0;
  while (i < entries.length) {
    var j = i + 1;
    if (entries[i].entryType == 'game_round') {
      while (j < entries.length && sameRun(entries[i], entries[j])) {
        j++;
      }
    }
    if (j - i >= 3) {
      rows.add(ActivityRow(entries.sublist(i, j)));
      i = j;
    } else {
      rows.add(ActivityRow([entries[i]]));
      i++;
    }
  }
  return rows;
}
