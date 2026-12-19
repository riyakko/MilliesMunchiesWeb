import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../theme/theme.dart';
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

  late bool _isSignUp = widget.initialSignUp;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(authControllerProvider).isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    final controller = ref.read(authControllerProvider.notifier);

    if (_isSignUp) {
      final result = await controller.signUp(
        username: _usernameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        phone: _phoneController.text,
        address: _addressController.text,
      );

      if (!mounted || !result.ok) return;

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
    setState(() {
      _isSignUp = signUp;
      _formKey.currentState?.reset();
    });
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
        title: GestureDetector(
          onTap: () => context.go('/'),
          child: Image.asset(
            'assets/images/logo.png',
            height: 38,
            fit: BoxFit.contain,
          ),
        ),
      ),
      body: SingleChildScrollView(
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
                    Text(
                      _isSignUp ? 'Create Your Account' : 'Welcome Back',
                      style: textTheme.headlineMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _isSignUp
                          ? 'Sign up to order fresh treats, save your delivery details, and track orders.'
                          : 'Sign in to access your account, orders, or kitchen dashboard.',
                      style: AppText.muted,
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
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          hintText: 'e.g. millie_baker',
                          prefixIcon: Icon(Icons.alternate_email),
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
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Mobile Number',
                          hintText: '09XX XXX XXXX',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                      ),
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
                            (password.length < 10 ||
                                !RegExp(r'[a-z]').hasMatch(password) ||
                                !RegExp(r'[A-Z]').hasMatch(password) ||
                                !RegExp(r'[0-9]').hasMatch(password))) {
                          return 'Use 10+ characters with uppercase, lowercase, and a number.';
                        }
                        if (!_isSignUp && password.isEmpty) {
                          return 'Please enter your password.';
                        }
                        return null;
                      },
                    ),
                    if (authState.errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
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
                                authState.errorMessage!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.danger,
                                ),
                              ),
                            ),
                          ],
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
    );
  }
}