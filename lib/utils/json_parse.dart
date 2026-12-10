/// Tolerant readers for API payloads. The backend sends decimals as strings,
/// so numbers can arrive in either form.
library;

/// Strips the backend's `{status, data}` envelope when present.
dynamic unwrapData(dynamic response) =>
    response is Map && response.containsKey('data')
        ? response['data']
        : response;

int asInt(dynamic value, [int fallback = 0]) => asIntOrNull(value) ?? fallback;

int? asIntOrNull(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return num.tryParse(value)?.toInt();
  return null;
}

double asDouble(dynamic value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

String asString(dynamic value, [String fallback = '']) =>
    value?.toString() ?? fallback;

bool asBool(dynamic value) => value == true || value == 1 || value == 'true';

DateTime? asDate(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString());

Map<String, dynamic> asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

/// Parses a list, accepting both a bare array and a `{results: [...]}` page.
List<T> asList<T>(dynamic value, T Function(Map<String, dynamic>) parse) {
  final items = value is Map ? value['results'] : value;
  if (items is! List) return <T>[];
  return items.whereType<Map>().map((item) => parse(asMap(item))).toList();
}
