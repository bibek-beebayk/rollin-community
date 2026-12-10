import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

/// A signed scratch or win reward link from the Hi-Rollin site.
class RewardLink {
  /// `scratch` or `win`.
  final String source;
  final String amount;
  final String rewardId;
  final String expires;
  final String signature;

  /// Every query parameter, which the server stores with the request.
  final Map<String, String> query;

  const RewardLink({
    required this.source,
    required this.amount,
    required this.rewardId,
    required this.expires,
    required this.signature,
    required this.query,
  });

  static const hosts = {'community.hrlzone.com'};

  /// Returns null for anything that isn't a complete reward link. The server
  /// checks the signature and expiry.
  static RewardLink? parse(Uri uri) {
    if (uri.scheme != 'https' || !hosts.contains(uri.host)) return null;
    final path = uri.path.replaceAll(RegExp(r'/+$'), '');
    if (path != '/redeem' && path != '/scratch-redeem') return null;

    final query = Map<String, String>.from(uri.queryParameters);
    if (path == '/scratch-redeem' && (query['source'] ?? '').isEmpty) {
      query['source'] = 'scratch';
    }
    String read(String key) => (query[key] ?? '').trim();

    final source = read('source').toLowerCase();
    final amount = read('amount');
    final value = double.tryParse(amount) ?? 0;
    if ((source != 'scratch' && source != 'win') ||
        value <= 0 ||
        read('reward_id').isEmpty ||
        read('signature').isEmpty ||
        (int.tryParse(read('expires')) ?? 0) <= 0) {
      return null;
    }
    return RewardLink(
      source: source,
      amount: amount,
      rewardId: read('reward_id'),
      expires: read('expires'),
      signature: read('signature'),
      query: query,
    );
  }
}

/// Holds an opened reward link until a signed-in player can act on it.
class RewardLinkService {
  static final ValueNotifier<RewardLink?> pending = ValueNotifier(null);
  static StreamSubscription<Uri>? _subscription;

  static void start() {
    // The stream also delivers the link that launched the app.
    _subscription ??= AppLinks().uriLinkStream.listen(
      (uri) {
        final link = RewardLink.parse(uri);
        if (link != null) pending.value = link;
      },
      onError: (Object e) => debugPrint('Deep link error: $e'),
    );
  }
}
