import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../services/google_auth.dart';
import '../widgets/auth_form.dart';
import 'verify_otp_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _googleBusy = false;
  bool _emailOptIn = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _showError(Object error) {
    if (!mounted) return;
    setState(() => _error = error.toString().replaceAll('Exception: ', ''));
  }

  Future<void> _handleRegister() async {
    if (_isLoading || _googleBusy) return;

    final username = _usernameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (username.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty) {
      _showError('Please fill in all fields.');
      return;
    }
    if (password != confirmPassword) {
      _showError('Passwords do not match.');
      return;
    }
    if (password.length < 6) {
      _showError('Password must be at least 6 characters.');
      return;
    }

    _clearError();
    setState(() => _isLoading = true);
    try {
      final emailSentTo = await context.read<AuthProvider>().register(
          username: username,
          email: email,
          userType: 'player',
          password: password,
          confirmPassword: confirmPassword,
          emailMarketingOptIn: _emailOptIn);

      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => VerifyOtpScreen(email: emailSentTo),
          ),
        );
      }
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Google creates the account, or signs in if the email already has one.
  Future<void> _handleGoogle() async {
    final authProvider = context.read<AuthProvider>();
    final chatProvider = context.read<ChatProvider>();
    final navigator = Navigator.of(context);
    _clearError();
    setState(() => _googleBusy = true);
    try {
      final idToken = await GoogleAuth.signIn();
      if (idToken == null) return;
      await authProvider.loginWithGoogle(idToken);
      unawaited(preloadStaffSession(authProvider, chatProvider));
      // Back to the root, which now shows the signed-in app.
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading || _googleBusy;

    return AuthScaffold(
      showBack: true,
      children: [
        const AuthHeader(subtitle: 'Create your account', logoWidth: 160),
        const SizedBox(height: 16),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthFieldLabel('Username'),
              TextField(
                key: const Key('register-username'),
                controller: _usernameController,
                onChanged: (_) => _clearError(),
                autofillHints: const [AutofillHints.newUsername],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration:
                    authDecoration('Choose a username', Icons.person_outline),
              ),
              const SizedBox(height: 12),
              const AuthFieldLabel('Email'),
              TextField(
                key: const Key('register-email'),
                controller: _emailController,
                onChanged: (_) => _clearError(),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                decoration:
                    authDecoration('Enter your email', Icons.email_outlined),
              ),
              const SizedBox(height: 12),
              const AuthFieldLabel('Password'),
              _passwordField(
                key: const Key('register-password'),
                controller: _passwordController,
                hint: 'At least 6 characters',
                action: TextInputAction.next,
                withToggle: true,
              ),
              const SizedBox(height: 12),
              const AuthFieldLabel('Confirm password'),
              _passwordField(
                key: const Key('register-confirm'),
                controller: _confirmPasswordController,
                hint: 'Type it again',
                action: TextInputAction.done,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AuthCheckbox(
          label: 'Email me about offers and rewards (optional)',
          value: _emailOptIn,
          onChanged: (value) => setState(() => _emailOptIn = value),
        ),
        const SizedBox(height: 12),
        // Next to the button, so it is in view when the form is submitted.
        if (_error != null) ...[
          AuthErrorBanner(_error!),
          const SizedBox(height: 12),
        ],
        AuthPrimaryButton(
          label: 'Create account',
          loading: _isLoading,
          onPressed: busy ? null : _handleRegister,
        ),
        GoogleSection(
          loading: _googleBusy,
          onPressed: busy ? null : _handleGoogle,
        ),
        const SizedBox(height: 8),
        AuthFooter(
          text: 'Already have an account?',
          link: 'Log in',
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }

  /// Both password fields share one show/hide state.
  Widget _passwordField({
    required Key key,
    required TextEditingController controller,
    required String hint,
    required TextInputAction action,
    bool withToggle = false,
  }) {
    final decoration = authDecoration(hint, Icons.lock_outline);

    return TextField(
      key: key,
      controller: controller,
      onChanged: (_) => _clearError(),
      onSubmitted:
          action == TextInputAction.done ? (_) => _handleRegister() : null,
      autofillHints: const [AutofillHints.newPassword],
      textInputAction: action,
      obscureText: !_showPassword,
      autocorrect: false,
      enableSuggestions: false,
      decoration: withToggle
          ? decoration.copyWith(
              suffixIcon: PasswordToggle(
                visible: _showPassword,
                onPressed: () =>
                    setState(() => _showPassword = !_showPassword),
              ),
            )
          : decoration,
    );
  }
}
