import '../utils/json_parse.dart';

/// Community numbers from `/api/analytics/home-stats/`.
class HomeStats {
  final int members;
  final int newMembersThisWeek;
  final int onlineNow;
  final int activeEvents;
  final int redeemableBonuses;
  final int pendingPoints;
  final int unansweredChats;
  final DateTime? oldestUnanswered;
  final DateTime? oldestPendingRedemption;

  const HomeStats({
    this.members = 0,
    this.newMembersThisWeek = 0,
    this.onlineNow = 0,
    this.activeEvents = 0,
    this.redeemableBonuses = 0,
    this.pendingPoints = 0,
    this.unansweredChats = 0,
    this.oldestUnanswered,
    this.oldestPendingRedemption,
  });

  factory HomeStats.fromJson(Map<String, dynamic> json) => HomeStats(
        members: asInt(json['active_members']),
        newMembersThisWeek: asInt(json['new_members_7d_total']),
        onlineNow: asInt(json['online_now']),
        activeEvents: asInt(json['active_events']),
        redeemableBonuses: asInt(json['redeemable_bonuses']),
        pendingPoints: asInt(json['pending_points_redemptions']),
        unansweredChats: asInt(json['unanswered_support_rooms']),
        oldestUnanswered: asDate(json['oldest_unanswered_support_at']),
        oldestPendingRedemption: asDate(json['oldest_pending_redemption_at']),
      );
}

/// One line of the recent activity feed.
class ActivityItem {
  /// `account`, `post`, `comment`, `event`, `reward` or `support`.
  final String kind;
  final String actor;
  final String action;
  final String target;
  final DateTime? createdAt;

  const ActivityItem({
    required this.kind,
    required this.actor,
    required this.action,
    this.target = '',
    this.createdAt,
  });

  factory ActivityItem.fromJson(Map<String, dynamic> json) => ActivityItem(
        kind: asString(json['kind']),
        actor: asString(asMap(json['actor'])['username'], 'System'),
        action: asString(json['action']),
        target: asString(json['target_title']),
        createdAt: asDate(json['created_at']),
      );

  String get text => '$actor $action $target'.trim();
}

typedef ActivityRow = ({String kind, String text, DateTime? createdAt});

/// Runs of new accounts become one line, as on the website.
List<ActivityRow> activityRows(List<ActivityItem> items, [DateTime? now]) {
  final today = now ?? DateTime.now();
  bool isToday(DateTime? time) {
    final local = time?.toLocal();
    return local != null &&
        local.year == today.year &&
        local.month == today.month &&
        local.day == today.day;
  }

  final rows = <ActivityRow>[];
  for (var i = 0; i < items.length;) {
    var end = i + 1;
    if (items[i].kind == 'account') {
      while (end < items.length && items[end].kind == 'account') {
        end++;
      }
    }
    final group = items.sublist(i, end);
    final allToday = group.every((item) => isToday(item.createdAt));
    rows.add((
      kind: group.first.kind,
      text: group.length > 1
          ? '${group.length} new members joined${allToday ? ' today' : ''}'
          : group.first.text,
      createdAt: group.first.createdAt,
    ));
    i = end;
  }
  return rows;
}
