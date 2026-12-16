import 'dart:async';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';
import '../models/user.dart';
import '../models/app_version.dart';
import '../services/google_auth.dart';
import '../services/notification_service.dart';
import '../utils/app_update.dart';

class AuthProvider with ChangeNotifier {
  static const _skippedVersionKey = 'skipped_app_version';

  final ApiClient _apiClient = ApiClient();
  User? _user;
  bool _isLoading = false; // default to false
  bool _isInitializing = true; // used for app startup

  bool get isStaff => _user?.isStaff ?? false;
  bool get isAgent => _user?.isAgent ?? false;

  User? get user => _user;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;
  bool get isAuthenticated => _user != null;
  ApiClient get apiClient => _apiClient;
  String? get accessToken => _apiClient.accessToken;

  bool _needsUpdate = false;
  AppVersion? _latestVersion;

  bool get needsUpdate => _needsUpdate;
  AppVersion? get latestVersion => _latestVersion;

  AuthProvider() {
    checkAuth();
  }

  Future<void> checkAuth() async {
    if (!_isInitializing) {
      _isInitializing = true;
      notifyListeners();
    }

    try {
      // Fast boot first (token + me), defer version check to background.
      await _finishBootSequence();
    } catch (e) {
      debugPrint('Auth check failed: $e');
      _user = null;
      await _apiClient.clearTokens();
    } finally {
      if (_isInitializing) {
        _isInitializing = false;
        notifyListeners();
      }
    }

    // Version check can run after first paint so startup feels snappier.
    unawaited(_checkAppVersionInBackground());
  }

  Future<void> _finishBootSequence() async {
    // Block initialization until native local storage completely yields tokens
    await _apiClient.loadTokens();

    if (_apiClient.accessToken != null) {
      final response = await _apiClient.get('/api/auth/me/');
      final data = response['data'] ?? response;
      final userData = data['user'] ?? data;
      _user = User.fromJson(userData);
    }
  }

  Future<void> _checkAppVersionInBackground() async {
    try {
      final versionResponse =
          await _apiClient.get('/api/auth/app-version/', skipAuth: true);
      final data = versionResponse['data'] ?? versionResponse;
      _latestVersion = AppVersion.fromJson(data);

      final packageInfo = await PackageInfo.fromPlatform();
      final prefs = await SharedPreferences.getInstance();
      final shouldPrompt = shouldPromptForUpdate(
        _latestVersion!,
        localVersion: packageInfo.version,
        localBuild: packageInfo.buildNumber,
        skippedVersion: prefs.getString(_skippedVersionKey),
      );

      if (shouldPrompt != _needsUpdate) {
        _needsUpdate = shouldPrompt;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to check app version: $e');
    }
  }

  Future<void> login(String username, String password) async {
    try {
      debugPrint('AuthProvider: Attempting login for $username');
      _isLoading = true;
      notifyListeners();

      final response = await _apiClient.post(
        '/api/auth/login/',
        body: {'username': username, 'password': password},
        skipAuth: true,
      );

      debugPrint(
          'AuthProvider: Login API success. Response keys: ${response.keys}');

      // Handle "data" wrapper if present
      final data = response['data'] ?? response;

      if (data['user'] == null) {
        debugPrint('AuthProvider Error: "user" key missing in data');
        throw Exception('Invalid response: missing user data');
      }

      debugPrint('AuthProvider: Parsing user...');
      final user = User.fromJson(data['user']);
      debugPrint(
          'AuthProvider: User parsed. Type: ${user.userType}, IsStaff: ${user.isStaff}');

      // REMOVED: Staff only check
      // if (!user.isStaff) {
      //   throw Exception('Access denied: Staff only');
      // }

      debugPrint('AuthProvider: Setting tokens...');
      await _apiClient.setTokens(data['access'], data['refresh']);

      _user = user;
      debugPrint('AuthProvider: Login complete. User set.');
    } catch (e) {
      debugPrint('AuthProvider: Login error: $e');
      _user = null;
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
      debugPrint(
          'AuthProvider: Notified listeners (Loading: $_isLoading, Authenticated: $isAuthenticated)');
    }
  }

  /// Signs in, or creates a player account, from a Google ID token.
  Future<void> loginWithGoogle(String idToken) async {
    _isLoading = true;
    notifyListeners();
    try {
      final response = await _apiClient.post(
        '/api/auth/google-login/',
        body: {'credential': idToken},
        skipAuth: true,
      );
      final data = response['data'] ?? response;
      final user = User.fromJson(data['user']);
      await _apiClient.setTokens(data['access'], data['refresh']);
      _user = user;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Called from the UpdateScreen when a user chooses to skip a non-mandatory update
  Future<void> skipUpdate() async {
    _needsUpdate = false;
    _isInitializing = true;
    notifyListeners();
    try {
      final version = _latestVersion?.versionCode;
      if (version != null) {
        // A failed save only means the prompt returns next launch.
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_skippedVersionKey, version);
        } catch (e) {
          debugPrint('Failed to save skipped version: $e');
        }
      }
      // Resume the boot sequence by skipping the version check
      await _finishBootSequence();
    } catch (e) {
      debugPrint('Skip update boot sequence failed: $e');
      _user = null;
      await _apiClient.clearTokens();
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    try {
      await _apiClient.post('/api/auth/logout/');
    } catch (e) {
      debugPrint('Logout error: $e');
    } finally {
      await NotificationService.forgetDevice();
      await _apiClient.clearTokens();
      _user = null;
      notifyListeners();
      unawaited(GoogleAuth.signOut());
    }
  }

  /// Permanently deletes the account on the server, then signs out. Throws,
  /// and stays signed in, if the server refuses.
  Future<void> deleteAccount() async {
    await _apiClient.delete('/api/auth/delete-account/');
    await NotificationService.forgetDevice();
    await _apiClient.clearTokens();
    _user = null;
    notifyListeners();
  }

  /// Register a new user. Returns the email address for OTP verification.
  Future<String> register({
    required String username,
    required String email,
    required String userType,
    required String password,
    required String confirmPassword,
    bool emailMarketingOptIn = false,
  }) async {
    final response = await _apiClient.post(
      '/api/auth/register/',
      body: {
        'username': username,
        'email': email,
        'user_type': userType,
        'password': password,
        'confirm_password': confirmPassword,
        'email_marketing_opt_in': emailMarketingOptIn,
      },
      skipAuth: true,
    );
    final data = response['data'] ?? response;
    return data['email'] as String;
  }

  /// Verify OTP and auto-login the user.
  Future<void> verifyOTP(String email, String otpCode) async {
    _isLoading = true;
    notifyListeners();

    try {
      final response = await _apiClient.post(
        '/api/auth/verify-otp/',
        body: {'email': email, 'otp_code': otpCode},
        skipAuth: true,
      );

      final data = response['data'] ?? response;
      await _apiClient.setTokens(data['access'], data['refresh']);
      _user = User.fromJson(data['user']);
    } catch (e) {
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Resend OTP to the given email.
  Future<void> resendOTP(String email) async {
    await _apiClient.post(
      '/api/auth/resend-otp/',
      body: {'email': email},
      skipAuth: true,
    );
  }

  /// Initiate user verification (request OTP for Game ID link)
  Future<void> initiateVerificationRequest() async {
    await _apiClient.post('/api/auth/initiate-verification-request/');
  }

  /// Verify user ID with OTP and Game ID
  Future<void> verifyUserID(String userId, String otp) async {
    final response = await _apiClient.post(
      '/api/auth/verify-user-id/',
      body: {'user_id': userId, 'otp': otp},
    );

    final data = response['data'] ?? response;

    if (data['status'] == 'verified' && _user != null) {
      // Update local user state
      _user = User(
        id: _user!.id,
        username: _user!.username,
        email: _user!.email,
        userType: _user!.userType,
        isVerified: true,
        verificationStatus: 'approved',
        avatar: _user!.avatar,
        profilePicture: _user!.profilePicture,
        agentAvailability: _user!.agentAvailability,
        agentStatusNote: _user!.agentStatusNote,
        needsUsernameSetup: _user!.needsUsernameSetup,
        externalUserId: userId,
        hasUsablePassword: _user!.hasUsablePassword,
      );
      notifyListeners();
    } else {
      throw Exception(data['message'] ?? 'Verification failed');
    }
  }

  /// Initiate Forgot Password (send OTP)
  Future<void> forgotPasswordInit(String email) async {
    await _apiClient.post(
      '/api/auth/forgot-password/initiate/',
      body: {'email': email},
      skipAuth: true,
    );
  }

  /// Verify OTP for Forgot Password
  Future<String> forgotPasswordVerify(String email, String otpCode) async {
    final response = await _apiClient.post(
      '/api/auth/forgot-password/verify-otp/',
      body: {'email': email, 'otp_code': otpCode},
      skipAuth: true,
    );
    final data = response['data'] ?? response;
    return data['reset_token'] as String;
  }

  /// Complete Forgot Password (set new password)
  Future<void> forgotPasswordConfirm(
      String resetToken, String newPassword, String confirmNewPassword) async {
    await _apiClient.post(
      '/api/auth/forgot-password/complete/',
      body: {
        'reset_token': resetToken,
        'new_password': newPassword,
        'confirm_new_password': confirmNewPassword,
      },
      skipAuth: true,
    );
  }

  /// Change Password for authenticated user
  Future<void> changePassword(
      String oldPassword, String newPassword, String confirmNewPassword) async {
    try {
      final response = await _apiClient.post(
        '/api/auth/change-password/',
        body: {
          'old_password': oldPassword,
          'new_password': newPassword,
          'confirm_new_password': confirmNewPassword,
        },
      );
      // Picks up that the account now has a password.
      final user = (response?['data'] ?? response)?['user'];
      if (user != null) {
        _user = User.fromJson(user);
        notifyListeners();
      }
    } catch (e) {
      // The API client throws a Map if the response is JSON error.
      // E.g. {"old_password":["Current password is incorrect."]}
      if (e is Map) {
        String errorMessage = "Failed to change password";
        if (e.containsKey('old_password')) {
          errorMessage = e['old_password'][0];
        } else if (e.containsKey('new_password')) {
          errorMessage = e['new_password'][0];
        } else if (e.containsKey('confirm_new_password')) {
          errorMessage = e['confirm_new_password'][0];
        } else if (e.containsKey('error')) {
          errorMessage = e['error'];
        }
        throw Exception(errorMessage);
      }
      rethrow;
    }
  }

  /// Sets the community username for accounts created without choosing one.
  Future<void> updateUsername(String username) async {
    final response = await _apiClient.post(
      '/api/auth/username/',
      body: {'username': username},
    );
    final data = response['data'] ?? response;
    _user = User.fromJson(data['user'] ?? data);
    notifyListeners();
  }

  Future<void> updateProfilePicture(String filePath) async {
    final response = await _apiClient.postMultipart(
      '/api/auth/profile/picture/',
      filePath,
      fieldName: 'profile_picture',
    );
    final data = response['data'] ?? response;
    final userData = data['user'] ?? data;
    _user = User.fromJson(userData);
    notifyListeners();
  }

  Future<void> requestEmailChangeOTP(String newEmail, String currentPassword) async {
    await _apiClient.post(
      '/api/auth/email-change/request/',
      body: {'new_email': newEmail, 'current_password': currentPassword},
    );
  }

  Future<void> verifyCurrentPassword(String currentPassword) async {
    await _apiClient.post(
      '/api/auth/verify-current-password/',
      body: {'current_password': currentPassword},
    );
  }

  Future<void> verifyEmailChangeOTP(String newEmail, String otpCode) async {
    final response = await _apiClient.post(
      '/api/auth/email-change/verify/',
      body: {'new_email': newEmail, 'otp_code': otpCode},
    );
    final data = response['data'] ?? response;
    final userData = data['user'] ?? data;
    _user = User.fromJson(userData);
    notifyListeners();
  }

  Future<void> updateAgentAvailability(
    String availability, {
    String statusNote = '',
  }) async {
    final response = await _apiClient.patch(
      '/api/auth/agent-availability/',
      body: {
        'agent_availability': availability,
        'agent_status_note': statusNote,
      },
    );
    final data = response['data'] ?? response;
    final userData = data['user'] ?? data;
    _user = User.fromJson(userData);
    notifyListeners();
  }
}
