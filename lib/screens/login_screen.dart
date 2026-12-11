import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../services/google_auth.dart';
import '../widgets/auth_form.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _rememberMe = false;
  bool _showPassword = false;
  bool _googleBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedUsername();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedUsername() async {
    final prefs = await SharedPreferences.getInstance();
    // Earlier versions saved the password in plain text. Delete any copy;
    // filling in passwords is left to the phone's password manager.
    await prefs.remove('saved_password');
    if (!mounted) return;
    setState(() {
      _rememberMe = prefs.getBool('remember_me') ?? false;
      if (_rememberMe) {
        _usernameController.text = prefs.getString('saved_username') ?? '';
      }
    });
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _showError(Object error) {
    if (!mounted) return;
    setState(() => _error = error.toString().replaceAll('Exception: ', ''));
  }

  Future<void> _handleLogin() async {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading) return;

    final username = _usernameController.text;
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Enter your username and password.');
      return;
    }

    _clearError();
    final chatProvider = context.read<ChatProvider>();
    final rememberMe = _rememberMe;
    try {
      await authProvider.login(username, password);

      unawaited(preloadStaffSession(authProvider, chatProvider));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_me', rememberMe);
      if (rememberMe) {
        await prefs.setString('saved_username', username);
      } else {
        await prefs.remove('saved_username');
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _handleGoogleLogin() async {
    final authProvider = context.read<AuthProvider>();
    final chatProvider = context.read<ChatProvider>();
    _clearError();
    setState(() => _googleBusy = true);
    try {
      final idToken = await GoogleAuth.signIn();
      if (idToken == null) return;
      await authProvider.loginWithGoogle(idToken);
      unawaited(preloadStaffSession(authProvider, chatProvider));
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  void _open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthProvider>().isLoading;
    final busy = isLoading || _googleBusy;
    final hasError = _error != null;

    return AuthScaffold(
      children: [
        const AuthHeader(subtitle: 'Welcome back'),
        const SizedBox(height: 24),
        if (_error != null) ...[
          AuthErrorBanner(_error!),
          const SizedBox(height: 16),
        ],
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthFieldLabel('Username'),
              TextField(
                key: const Key('login-username'),
                controller: _usernameController,
                onChanged: (_) => _clearError(),
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration: authDecoration(
                    'Enter your username', Icons.person_outline,
                    hasError: hasError),
              ),
              const SizedBox(height: 16),
              const AuthFieldLabel('Password'),
              TextField(
                key: const Key('login-password'),
                controller: _passwordController,
                onChanged: (_) => _clearError(),
                onSubmitted: (_) => _handleLogin(),
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: authDecoration(
                        'Enter your password', Icons.lock_outline,
                        hasError: hasError)
                    .copyWith(
                  suffixIcon: PasswordToggle(
                    visible: _showPassword,
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AuthCheckbox(
              label: 'Remember me',
              value: _rememberMe,
              onChanged: (value) => setState(() => _rememberMe = value),
            ),
            TextButton(
              onPressed: () => _open(const ForgotPasswordScreen()),
              style: authLinkStyle,
              child: const Text('Forgot password?'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AuthPrimaryButton(
          label: 'Log in',
          loading: isLoading && !_googleBusy,
          onPressed: busy ? null : _handleLogin,
        ),
        GoogleSection(
          loading: _googleBusy,
          onPressed: busy ? null : _handleGoogleLogin,
        ),
        const SizedBox(height: 24),
        AuthFooter(
          text: 'New here?',
          link: 'Create an account',
          onTap: () => _open(const RegisterScreen()),
        ),
      ],
    );
  }
}
