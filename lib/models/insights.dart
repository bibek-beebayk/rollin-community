import '../utils/json_parse.dart';

/// A label with a number, e.g. a page and its visits.
typedef Bucket = ({String label, int count});

/// One day of a chart.
typedef DayValue = ({DateTime date, double value});

String _words(String value) => value.replaceAll('_', ' ');

List<Bucket> _buckets(dynamic json) => asList(
    json,
    (row) => (
          label: _words(asString(row['label'], 'Unknown')),
          count: asInt(row['count']),
        ));

List<DayValue> _days(dynamic json, String key) => asList(
    json,
    (row) => (
          date: asDate(row['date']) ?? DateTime(2000),
          value: asDouble(row[key]),
        ));

class AnalyticsEvent {
  final String title;
  final String where;
  final String username;
  final DateTime? createdAt;

  const AnalyticsEvent({
    required this.title,
    required this.where,
    required this.username,
    this.createdAt,
  });

  factory AnalyticsEvent.fromJson(Map<String, dynamic> json) {
    final name = asString(json['event_name']);
    return AnalyticsEvent(
      title: [
        _words(asString(json['event_type'])),
        if (name.isNotEmpty) _words(name),
      ].join(' / '),
      where: asString(json['path'], asString(json['source'])),
      username: asString(asMap(json['user'])['username']),
      createdAt: asDate(json['created_at']),
    );
  }
}

/// Visits, sign-ups and logins, from `/api/analytics/dashboard/`.
class Traffic {
  final int visits;
  final int uniqueVisitors;
  final int registrations;
  final int logins;
  final double registrationRate;
  final double visitChange;
  final List<DayValue> visitsByDay;
  final List<DayValue> registrationsByDay;
  final List<DayValue> loginsByDay;

  /// Title → rows, in the order shown.
  final Map<String, List<Bucket>> breakdowns;
  final List<AnalyticsEvent> recentEvents;

  const Traffic({
    required this.visits,
    required this.uniqueVisitors,
    required this.registrations,
    required this.logins,
    required this.registrationRate,
    required this.visitChange,
    required this.visitsByDay,
    required this.registrationsByDay,
    required this.loginsByDay,
    required this.breakdowns,
    required this.recentEvents,
  });

  factory Traffic.fromJson(Map<String, dynamic> json) {
    final kpis = asMap(json['kpis']);
    return Traffic(
      visits: asInt(kpis['visits']),
      uniqueVisitors: asInt(kpis['unique_visitors']),
      registrations: asInt(kpis['registrations']),
      logins: asInt(kpis['logins']),
      registrationRate: asDouble(kpis['registration_rate']),
      visitChange: asDouble(kpis['visit_change_percent']),
      visitsByDay: _days(json['trends'], 'visits'),
      registrationsByDay: _days(json['trends'], 'registrations'),
      loginsByDay: _days(json['trends'], 'logins'),
      breakdowns: {
        'Top pages': _buckets(json['top_pages']),
        'Traffic sources': _buckets(json['traffic_sources']),
        'User types': _buckets(json['user_types']),
        'Devices': _buckets(json['devices']),
        'Browsers': _buckets(json['browsers']),
        'Locations': _buckets(json['locations']),
      },
      recentEvents:
          asList(json['recent_events'], AnalyticsEvent.fromJson),
    );
  }
}

/// Payouts and redemption requests, from `/api/analytics/business/`.
class Business {
  final double paidOut;
  final double paidOutChange;
  final int requests;
  final int paidCount;
  final int rejectedCount;
  final double approvalRate;
  final double? medianHoursToApprove;
  final double? oldestWaitingHours;
  final List<DayValue> paidByDay;
  final List<Bucket> funnel;
  final List<Bucket> sources;
  final List<Bucket> rejectionReasons;

  const Business({
    required this.paidOut,
    required this.paidOutChange,
    required this.requests,
    required this.paidCount,
    required this.rejectedCount,
    required this.approvalRate,
    required this.medianHoursToApprove,
    required this.oldestWaitingHours,
    required this.paidByDay,
    required this.funnel,
    required this.sources,
    required this.rejectionReasons,
  });

  factory Business.fromJson(Map<String, dynamic> json) {
    final kpis = asMap(json['kpis']);
    double? optional(String key) =>
        kpis[key] == null ? null : asDouble(kpis[key]);
    Bucket labelled(Map<String, dynamic> row, [String key = 'label']) =>
        (label: asString(row[key]), count: asInt(row['count']));
    return Business(
      paidOut: asDouble(kpis['paid_out']),
      paidOutChange: asDouble(kpis['paid_out_change_percent']),
      requests: asInt(kpis['requests_total']),
      paidCount: asInt(kpis['paid_count']),
      rejectedCount: asInt(kpis['rejected_count']),
      approvalRate: asDouble(kpis['approval_rate']),
      medianHoursToApprove: optional('median_hours_to_approve'),
      oldestWaitingHours: optional('oldest_waiting_hours'),
      paidByDay: _days(json['paid_out_by_day'], 'amount'),
      funnel: asList(json['funnel'], labelled),
      sources: asList(json['requests_by_source'], labelled),
      rejectionReasons: asList(
          json['rejection_reasons'], (row) => labelled(row, 'reason')),
    );
  }
}
