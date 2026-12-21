import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../theme/theme.dart';
import '../../widgets/artisan_backdrop.dart';
import '../../widgets/content_container.dart';
import '../../widgets/gradient_button.dart';
import 'auth_controller.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.initialSignUp = false,
    this.redirectTo,
  });

  final bool initialSignUp;
  final String? redirectTo;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  late bool _isSignUp = widget.initialSignUp;
  bool _obscurePassword = true;
  String? _existingAccountEmail;
  bool _phoneAlreadyRegistered = false;
  Timer? _usernameDebounce;
  bool _checkingUsername = false;
  bool? _usernameAvailable;
  List<String> _usernameSuggestions = const [];
  String _lastCheckedUsername = '';
  Timer? _phoneDebounce;
  bool _checkingPhone = false;
  bool? _phoneAvailable;
  String _lastCheckedPhone = '';
  Timer? _resendCooldownTimer;
  int _resendCooldownSeconds = 0;
  DateTime? _resetCooldownUntil;

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _phoneDebounce?.cancel();
    _resendCooldownTimer?.cancel();
    _usernameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendCooldownTimer?.cancel();
    setState(() => _resendCooldownSeconds = 60);
    _resendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _resendCooldownSeconds = 0);
      } else {
        setState(() => _resendCooldownSeconds--);
      }
    });
  }

  Future<void> _resendConfirmation() async {
    if (_resendCooldownSeconds > 0 ||
        ref.read(authControllerProvider).isLoading) {
      return;
    }
    final email = _emailController.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Enter a valid email address to resend confirmation.'),
          ),
        );
      return;
    }

    final ok = await ref
        .read(authControllerProvider.notifier)
        .resendConfirmationEmail(email);
    if (!mounted) return;
    if (ok) {
      _startResendCooldown();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Confirmation email sent to $email. Please check your inbox.',
            ),
          ),
        );
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final submittedEmail = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: _emailController.text.trim(),
        cooldownUntil: _resetCooldownUntil,
        onSend: (email) async {
          final controller = ref.read(authControllerProvider.notifier);
          final ok = await controller.sendPasswordResetEmail(email);
          if (ok) {
            _resetCooldownUntil =
                DateTime.now().add(const Duration(seconds: 60));
            return null;
          }
          final error = ref.read(authControllerProvider).errorMessage ??
              'We couldn’t send the reset link. Please try again.';
          controller.clearError();
          return error;
        },
      ),
    );

    if (!mounted || submittedEmail == null || submittedEmail.isEmpty) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'If an account exists for $submittedEmail, a password reset link has been sent.',
          ),
        ),
      );
  }

  void _onPhoneChanged(String value) {
    _phoneDebounce?.cancel();
    final normalized = AuthController.normalizePhoneNumber(value);

    if (_phoneAvailable != null || _phoneAlreadyRegistered) {
      setState(() {
        _phoneAvailable = null;
        _phoneAlreadyRegistered = false;
        _checkingPhone = false;
      });
    }

    if (!_isSignUp ||
        normalized == null ||
        !AuthController.isValidMobileNumber(value)) {
      return;
    }

    _phoneDebounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted || !_isSignUp) return;
      final current = AuthController.normalizePhoneNumber(_phoneController.text);
      if (current != normalized) return;

      setState(() {
        _checkingPhone = true;
        _lastCheckedPhone = normalized;
      });

      final result = await ref
          .read(authControllerProvider.notifier)
          .checkPhoneAvailability(normalized);

      if (!mounted ||
          AuthController.normalizePhoneNumber(_phoneController.text) !=
              normalized) {
        return;
      }
      setState(() {
        _checkingPhone = false;
        if (!result.verifiedByServer) {
          _phoneAvailable = null;
        } else {
          _phoneAvailable = result.available;
          _phoneAlreadyRegistered = !result.available;
        }
      });
    });
  }

  void _onUsernameChanged(String value) {
    _usernameDebounce?.cancel();
    final trimmed = value.trim();

    if (_usernameSuggestions.isNotEmpty || _usernameAvailable != null) {
      setState(() {
        _usernameSuggestions = const [];
        _usernameAvailable = null;
        _checkingUsername = false;
      });
    }

    if (!_isSignUp || trimmed.length < 3 || trimmed.length > 80) {
      return;
    }

    _usernameDebounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted || !_isSignUp) return;
      final current = _usernameController.text.trim();
      if (current != trimmed) return;

      setState(() {
        _checkingUsername = true;
        _lastCheckedUsername = current;
      });

      final result = await ref
          .read(authControllerProvider.notifier)
          .checkUsernameAvailability(current);

      if (!mounted || _usernameController.text.trim() != current) return;
      setState(() {
        _checkingUsername = false;
        if (!result.verifiedByServer) {
          _usernameAvailable = null;
          _usernameSuggestions = const [];
        } else {
          _usernameAvailable = result.available;
          _usernameSuggestions = result.suggestions;
        }
      });
    });
  }

  void _applyUsernameSuggestion(String suggestion) {
    _usernameDebounce?.cancel();
    ref.read(authControllerProvider.notifier).clearError();
    _usernameController.value = TextEditingValue(
      text: suggestion,
      selection: TextSelection.collapsed(offset: suggestion.length),
    );
    setState(() {
      _checkingUsername = false;
      _usernameAvailable = true;
      _usernameSuggestions = const [];
      _lastCheckedUsername = suggestion;
    });
  }

  Future<void> _submit() async {
    if (ref.read(authControllerProvider).isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    if (_existingAccountEmail != null || _phoneAlreadyRegistered) {
      setState(() {
        _existingAccountEmail = null;
        _phoneAlreadyRegistered = false;
      });
    }

    final controller = ref.read(authControllerProvider.notifier);

    if (_isSignUp) {
      final submittedEmail = _emailController.text.trim();
      final result = await controller.signUp(
        username: _usernameController.text,
        email: submittedEmail,
        password: _passwordController.text,
        phone: _phoneController.text,
        address: _addressController.text,
      );

      if (!mounted) return;
      if (result.emailAlreadyRegistered) {
        setState(() => _existingAccountEmail = submittedEmail);
        return;
      }
      if (result.usernameTaken) {
        setState(() {
          _usernameAvailable = false;
          _usernameSuggestions = result.usernameSuggestions;
          _lastCheckedUsername = _usernameController.text.trim();
        });
        return;
      }
      if (result.phoneAlreadyRegistered) {
        setState(() {
          _phoneAvailable = false;
          _phoneAlreadyRegistered = true;
          _lastCheckedPhone =
              AuthController.normalizePhoneNumber(_phoneController.text) ?? '';
        });
        return;
      }
      if (!result.ok) return;

      if (result.needsEmailConfirmation) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Account created! Please check your email to confirm your account before signing in.',
              ),
            ),
          );
        setState(() => _isSignUp = false);
      } else {
        _navigateAfterAuth();
      }
    } else {
      final ok = await controller.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (!mounted || !ok) return;
      _navigateAfterAuth();
    }
  }

  void _navigateAfterAuth() {
    final auth = ref.read(authControllerProvider);
    final redirect = widget.redirectTo;

    if (redirect != null && redirect.isNotEmpty) {
      context.go(redirect);
      return;
    }

    if (auth.profile?.isStaffOrAdmin ?? false) {
      context.go(auth.profile?.isAdmin ?? false ? '/admin' : '/staff/orders');
    } else {
      context.go('/');
    }
  }

  void _switchMode(bool signUp) {
    if (_isSignUp == signUp) return;
    _usernameDebounce?.cancel();
    _phoneDebounce?.cancel();
    ref.read(authControllerProvider.notifier).clearError();
    setState(() {
      _isSignUp = signUp;
      _existingAccountEmail = null;
      _phoneAlreadyRegistered = false;
      _checkingUsername = false;
      _usernameAvailable = null;
      _usernameSuggestions = const [];
      _checkingPhone = false;
      _phoneAvailable = null;
      _formKey.currentState?.reset();
    });
  }

  void _switchToLoginWithEmail(String email) {
    _usernameDebounce?.cancel();
    _phoneDebounce?.cancel();
    ref.read(authControllerProvider.notifier).clearError();
    setState(() {
      _isSignUp = false;
      _existingAccountEmail = null;
      _phoneAlreadyRegistered = false;
      _checkingUsername = false;
      _usernameAvailable = null;
      _usernameSuggestions = const [];
      _checkingPhone = false;
      _phoneAvailable = null;
    });
    _emailController.text = email;
    _passwordController.clear();
    _passwordFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
        title: Semantics(
          button: true,
          label: "Millie's Munchies home",
          child: InkWell(
            onTap: () => context.go('/'),
            borderRadius: AppRadius.inputAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Image.asset(
                'assets/images/logo.png',
                height: 38,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
      body: ArtisanBackdrop(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
        child: ContentContainer(
          maxWidth: 480,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 150),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeOut,
                      child: Column(
                        key: ValueKey('auth-header-$_isSignUp'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.asset(
                                  'assets/images/favicon.png',
                                  width: 36,
                                  height: 36,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  _isSignUp
                                      ? 'Create Your Account'
                                      : 'Welcome Back',
                                  style: textTheme.headlineMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            _isSignUp
                                ? 'Sign up to order fresh treats, save your delivery details, and track orders.'
                                : 'Sign in to access your account, orders, or kitchen dashboard.',
                            style: AppText.muted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Login'),
                          icon: Icon(Icons.login),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Sign Up'),
                          icon: Icon(Icons.person_add_outlined),
                        ),
                      ],
                      selected: {_isSignUp},
                      onSelectionChanged: authState.isLoading
                          ? null
                          : (selection) => _switchMode(selection.first),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    if (_isSignUp) ...[
                      TextFormField(
                        controller: _usernameController,
                        textInputAction: TextInputAction.next,
                        onChanged: _onUsernameChanged,
                        decoration: InputDecoration(
                          labelText: 'Username',
                          hintText: 'e.g. millie_baker',
                          prefixIcon: const Icon(Icons.alternate_email),
                          suffixIcon: _checkingUsername
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : _usernameAvailable == true
                                  ? const Icon(
                                      Icons.check_circle_outline,
                                      color: AppColors.ok,
                                    )
                                  : _usernameAvailable == false
                                      ? const Icon(
                                          Icons.error_outline,
                                          color: AppColors.danger,
                                        )
                                      : null,
                        ),
                        validator: (value) {
                          if (!_isSignUp) return null;
                          final v = value?.trim() ?? '';
                          if (v.length < 3) {
                            return 'Username must be at least 3 characters.';
                          }
                          if (v.length > 80) {
                            return 'Username must be 80 characters or fewer.';
                          }
                          if (_usernameAvailable == false &&
                              v == _lastCheckedUsername) {
                            return 'That username is already taken.';
                          }
                          return null;
                        },
                      ),
                      if (_usernameSuggestions.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.flashErrorBg,
                            borderRadius: AppRadius.inputAll,
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'That username is already taken. Try one of these:',
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  for (final suggestion in _usernameSuggestions)
                                    ActionChip(
                                      label: Text(suggestion),
                                      avatar: const Icon(
                                        Icons.add_circle_outline,
                                        size: 16,
                                      ),
                                      onPressed: () =>
                                          _applyUsernameSuggestion(suggestion),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        onChanged: _onPhoneChanged,
                        decoration: InputDecoration(
                          labelText: 'Mobile Number',
                          hintText: '09XX XXX XXXX',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          suffixIcon: _checkingPhone
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : _phoneAvailable == true
                                  ? const Icon(
                                      Icons.check_circle_outline,
                                      color: AppColors.ok,
                                    )
                                  : _phoneAvailable == false
                                      ? const Icon(
                                          Icons.error_outline,
                                          color: AppColors.danger,
                                        )
                                      : null,
                        ),
                        validator: (value) {
                          if (!_isSignUp) return null;
                          final raw = value?.trim() ?? '';
                          if (raw.isEmpty) {
                            return 'Please enter your mobile number.';
                          }
                          if (!AuthController.isValidMobileNumber(raw)) {
                            return 'Enter a valid mobile number (e.g. 0917 123 4567).';
                          }
                          final normalized =
                              AuthController.normalizePhoneNumber(raw);
                          if (_phoneAvailable == false &&
                              normalized == _lastCheckedPhone) {
                            return 'That mobile number is already registered.';
                          }
                          return null;
                        },
                      ),
                      if (_phoneAvailable == false) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'This mobile number is already linked to an account.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.danger,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => _switchMode(false),
                              child: const Text('Log in'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _addressController,
                        maxLines: 2,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Delivery Address (optional)',
                          hintText: 'Street, Barangay, City / Municipality',
                          prefixIcon: Icon(Icons.location_on_outlined),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        hintText: 'you@example.com',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(email)) {
                          return 'Please enter a valid email address.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _passwordController,
                      focusNode: _passwordFocusNode,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        _isSignUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                      validator: (value) {
                        final password = value ?? '';
                        if (_isSignUp &&
                            !AuthController.isStrongPassword(password)) {
                          return 'Use 10+ characters with uppercase, lowercase, and a number.';
                        }
                        if (!_isSignUp && password.isEmpty) {
                          return 'Please enter your password.';
                        }
                        return null;
                      },
                    ),
                    if (!_isSignUp) ...[
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: authState.isLoading
                              ? null
                              : _showForgotPasswordDialog,
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    ],
                    if (authState.errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.1),
                            borderRadius: AppRadius.inputAll,
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.error_outline,
                                    size: 18,
                                    color: AppColors.danger,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      authState.errorMessage!,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!_isSignUp && authState.emailNotConfirmed) ...[
                                const SizedBox(height: AppSpacing.sm),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    onPressed: authState.isLoading ||
                                            _resendCooldownSeconds > 0
                                        ? null
                                        : _resendConfirmation,
                                    icon: const Icon(
                                      Icons.mark_email_read_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _resendCooldownSeconds > 0
                                          ? 'Resend in ${_resendCooldownSeconds}s'
                                          : 'Resend confirmation email',
                                    ),
                                  ),
                                ),
                              ],
                              if (_isSignUp &&
                                  (_existingAccountEmail != null ||
                                      _phoneAlreadyRegistered)) ...[
                                const SizedBox(height: AppSpacing.sm),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    onPressed: authState.isLoading
                                        ? null
                                        : () {
                                            if (_existingAccountEmail != null) {
                                              _switchToLoginWithEmail(
                                                _existingAccountEmail!,
                                              );
                                            } else {
                                              _switchMode(false);
                                            }
                                          },
                                    icon: const Icon(Icons.login, size: 16),
                                    label: Text(
                                      _existingAccountEmail != null
                                          ? 'Log in with $_existingAccountEmail'
                                          : 'Log in instead',
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    GradientButton(
                      expand: true,
                      loading: authState.isLoading,
                      onPressed: _submit,
                      child: Text(_isSignUp ? 'Create Account' : 'Login'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _isSignUp
                              ? 'Already have an account?'
                              : "Don't have an account?",
                          style: AppText.muted.copyWith(fontSize: 13),
                        ),
                        TextButton(
                          onPressed: () => _switchMode(!_isSignUp),
                          child: Text(_isSignUp ? 'Login' : 'Sign Up'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.onSend,
    this.cooldownUntil,
  });

  final String initialEmail;
  final Future<String?> Function(String email) onSend;
  final DateTime? cooldownUntil;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  bool _sending = false;
  String? _errorMessage;
  Timer? _cooldownTimer;
  int _cooldownSeconds = 0;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
    _syncCooldown();
  }

  void _syncCooldown() {
    final until = widget.cooldownUntil;
    if (until == null) return;
    final remaining = until.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) return;
    _cooldownSeconds = remaining;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final left = until.difference(DateTime.now()).inSeconds;
      if (left <= 0) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds = left);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || _cooldownSeconds > 0) return;
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    setState(() {
      _sending = true;
      _errorMessage = null;
    });

    final error = await widget.onSend(email);
    if (!mounted) return;

    if (error != null) {
      setState(() {
        _sending = false;
        _errorMessage = error;
      });
      return;
    }

    Navigator.of(context).pop(email);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: const Text('Reset Password'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Enter the email address for your account and we will send you a password reset link.',
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _emailController,
              enabled: !_sending,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Email Address',
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  return 'Please enter a valid email address.';
                }
                return null;
              },
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.1),
                    borderRadius: AppRadius.inputAll,
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 18,
                        color: AppColors.danger,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: (_sending || _cooldownSeconds > 0) ? null : _submit,
          child: _sending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  _cooldownSeconds > 0
                      ? 'Wait ${_cooldownSeconds}s'
                      : 'Send Reset Link',
                ),
        ),
      ],
    );
  }
}