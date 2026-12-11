import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../config/app_config.dart';

/// Google's side of "Continue with Google". Needs an Android OAuth client for
/// this package name and signing key in the same Google Cloud project as
/// [AppConfig.googleWebClientId].
class GoogleAuth {
  static Future<void>? _setup;

  static Future<void> _ensureSetup() => _setup ??= GoogleSignIn.instance
          .initialize(serverClientId: AppConfig.googleWebClientId)
          .catchError((Object e) {
        _setup = null;
        throw e;
      });

  /// Shows the account picker and returns the ID token for the backend, or
  /// null if the user backed out.
  static Future<String?> signIn() async {
    await _ensureSetup();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null) {
        throw Exception('Google did not return a sign-in token.');
      }
      return token;
    } on GoogleSignInException catch (e) {
      debugPrint('Google sign-in: ${e.code} ${e.description}');
      // Android reports a missing or mismatched OAuth client as "canceled"
      // with error 16, which must not be silently ignored.
      final misconfigured = e.description?.contains('[16]') ?? false;
      if (e.code == GoogleSignInExceptionCode.canceled && !misconfigured) {
        return null;
      }
      throw Exception('Google sign-in failed. Please try again, or log in '
          'with your username and password.');
    }
  }

  /// Forgets the chosen account so the next sign-in asks again.
  static Future<void> signOut() async {
    try {
      await _ensureSetup();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google sign-out: $e');
    }
  }
}
