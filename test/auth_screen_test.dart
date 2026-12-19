import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:millies_munchies/features/auth/auth_controller.dart';
import 'package:millies_munchies/features/auth/auth_screen.dart';
import 'package:millies_munchies/features/auth/reset_password_screen.dart';
import 'package:millies_munchies/theme/app_theme.dart';
import 'package:millies_munchies/widgets/gradient_button.dart';

void main() {
  test('normalizes equivalent Philippine mobile number formats', () {
    expect(AuthController.normalizePhoneNumber('0917 123 4567'), '+639171234567');
    expect(AuthController.normalizePhoneNumber('0917-123-4567'), '+639171234567');
    expect(AuthController.normalizePhoneNumber('639171234567'), '+639171234567');
    expect(AuthController.normalizePhoneNumber('+639171234567'), '+639171234567');
    expect(AuthController.normalizePhoneNumber('9171234567'), '+639171234567');
    expect(AuthController.isValidMobileNumber('0917 123 4567'), isTrue);
    expect(AuthController.isValidMobileNumber('12345'), isFalse);
  });

  testWidgets(
      'sign up informs user when email is already registered and lets them switch to login with that email',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider
              .overrideWith(_AlreadyRegisteredAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuthScreen(initialSignUp: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'millie_fan',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mobile Number'),
      '0917 123 4567',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'existing@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'StrongPass123',
    );

    final createBtn = find.text('Create Account');
    await tester.ensureVisible(createBtn);
    await tester.tap(createBtn);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'An account with existing@example.com is already registered. Log in instead.',
      ),
      findsOneWidget,
    );

    final loginWithEmailBtn = find.text('Log in with existing@example.com');
    expect(loginWithEmailBtn, findsOneWidget);

    await tester.ensureVisible(loginWithEmailBtn);
    await tester.tap(loginWithEmailBtn);
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(
      find.text(
        'An account with existing@example.com is already registered. Log in instead.',
      ),
      findsNothing,
    );

    final emailField = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Email Address'),
    );
    expect(emailField.controller?.text, 'existing@example.com');
  });

  testWidgets(
      'sign up shows available username suggestions when username is taken and tapping one fills the field',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TakenUsernameAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuthScreen(initialSignUp: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'millie_baker',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(
      find.text('That username is already taken. Try one of these:'),
      findsOneWidget,
    );
    expect(find.text('millie_baker2'), findsOneWidget);
    expect(find.text('millie_baker_ph'), findsOneWidget);

    await tester.tap(find.text('millie_baker_ph'));
    await tester.pumpAndSettle();

    final usernameField = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Username'),
    );
    expect(usernameField.controller?.text, 'millie_baker_ph');
    expect(
      find.text('That username is already taken. Try one of these:'),
      findsNothing,
    );
  });

  testWidgets(
      'sign up warns when mobile number is already registered and offers login switch',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TakenPhoneAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuthScreen(initialSignUp: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mobile Number'),
      '0917 555 0101',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(
      find.text('This mobile number is already linked to an account.'),
      findsOneWidget,
    );

    final logInBtn = find.widgetWithText(TextButton, 'Log in');
    await tester.ensureVisible(logInBtn);
    await tester.tap(logInBtn);
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
  });

  testWidgets(
      'login shows resend confirmation button with 60s cooldown when email is unconfirmed',
      (tester) async {
    final controller = _UnconfirmedLoginAuthController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuthScreen(initialSignUp: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'pending@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'StrongPass123',
    );

    final loginBtn = find.widgetWithText(GradientButton, 'Login');
    await tester.ensureVisible(loginBtn);
    await tester.tap(loginBtn);
    await tester.pumpAndSettle();

    final resendBtn = find.text('Resend confirmation email');
    expect(resendBtn, findsOneWidget);

    await tester.ensureVisible(resendBtn);
    await tester.tap(resendBtn);
    await tester.pumpAndSettle();

    expect(controller.resentEmail, 'pending@example.com');
    expect(
      find.text(
        'Confirmation email sent to pending@example.com. Please check your inbox.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('forgot password dialog sends password reset email',
      (tester) async {
    final controller = _ForgotPasswordAuthController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuthScreen(initialSignUp: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'baker@example.com',
    );

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
    await tester.tap(find.text('Send Reset Link'));
    await tester.pumpAndSettle();

    expect(controller.resetEmail, 'baker@example.com');
    expect(
      find.text(
        'If an account exists for baker@example.com, a password reset link has been sent.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'forgot password dialog keeps rate-limit error inside the modal without closing',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider
              .overrideWith(_RateLimitedForgotPasswordAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AuthScreen(initialSignUp: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'baker@example.com',
    );

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send Reset Link'));
    await tester.pumpAndSettle();

    // Dialog stays open and displays the error inside AlertDialog.
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(
          'Too many email requests right now. Please wait a minute and try again.',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('reset password screen validates strength and matching password',
      (tester) async {
    final controller = _ResetPasswordAuthController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ResetPasswordScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'New Password'),
      'weak',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm New Password'),
      'mismatch',
    );

    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(
      find.text('Use 10+ characters with uppercase, lowercase, and a number.'),
      findsOneWidget,
    );
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(controller.updatedPassword, isNull);
  });
}

class _AlreadyRegisteredAuthController extends AuthController {
  @override
  AuthSessionState build() => const AuthSessionState();

  @override
  Future<UsernameAvailability> checkUsernameAvailability(
    String rawUsername,
  ) async {
    return const UsernameAvailability(available: true, verifiedByServer: true);
  }

  @override
  Future<PhoneAvailability> checkPhoneAvailability(String rawPhone) async {
    return PhoneAvailability(
      available: true,
      normalized: AuthController.normalizePhoneNumber(rawPhone),
      verifiedByServer: true,
    );
  }

  @override
  Future<
      ({
        bool ok,
        bool needsEmailConfirmation,
        bool emailAlreadyRegistered,
        bool usernameTaken,
        bool phoneAlreadyRegistered,
        List<String> usernameSuggestions,
      })> signUp({
    required String username,
    required String email,
    required String password,
    String? phone,
    String? address,
  }) async {
    final trimmed = email.trim();
    state = state.copyWith(
      isLoading: false,
      errorMessage:
          'An account with $trimmed is already registered. Log in instead.',
    );
    return (
      ok: false,
      needsEmailConfirmation: false,
      emailAlreadyRegistered: true,
      usernameTaken: false,
      phoneAlreadyRegistered: false,
      usernameSuggestions: const <String>[],
    );
  }
}

class _TakenUsernameAuthController extends AuthController {
  @override
  AuthSessionState build() => const AuthSessionState();

  @override
  Future<UsernameAvailability> checkUsernameAvailability(
    String rawUsername,
  ) async {
    if (rawUsername.trim().toLowerCase() == 'millie_baker') {
      return const UsernameAvailability(
        available: false,
        suggestions: ['millie_baker2', 'millie_baker_ph', 'millie_baker_26'],
        verifiedByServer: true,
      );
    }
    return const UsernameAvailability(available: true, verifiedByServer: true);
  }
}

class _TakenPhoneAuthController extends AuthController {
  @override
  AuthSessionState build() => const AuthSessionState();

  @override
  Future<PhoneAvailability> checkPhoneAvailability(String rawPhone) async {
    final normalized = AuthController.normalizePhoneNumber(rawPhone);
    if (normalized == '+639175550101') {
      return const PhoneAvailability(
        available: false,
        normalized: '+639175550101',
        verifiedByServer: true,
      );
    }
    return PhoneAvailability(
      available: true,
      normalized: normalized,
      verifiedByServer: true,
    );
  }
}

class _UnconfirmedLoginAuthController extends AuthController {
  String? resentEmail;

  @override
  AuthSessionState build() => const AuthSessionState();

  @override
  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = const AuthSessionState(
      isLoading: false,
      errorMessage: 'Please confirm your email address before signing in.',
      emailNotConfirmed: true,
    );
    return false;
  }

  @override
  Future<bool> resendConfirmationEmail(String email) async {
    resentEmail = email.trim();
    state = state.copyWith(isLoading: false, clearError: true);
    return true;
  }
}

class _ForgotPasswordAuthController extends AuthController {
  String? resetEmail;

  @override
  AuthSessionState build() => const AuthSessionState();

  @override
  Future<bool> sendPasswordResetEmail(String email) async {
    resetEmail = email.trim();
    state = state.copyWith(isLoading: false, clearError: true);
    return true;
  }
}

class _RateLimitedForgotPasswordAuthController extends AuthController {
  @override
  AuthSessionState build() => const AuthSessionState();

  @override
  Future<bool> sendPasswordResetEmail(String email) async {
    state = state.copyWith(
      isLoading: false,
      errorMessage:
          'Too many email requests right now. Please wait a minute and try again.',
    );
    return false;
  }
}

class _ResetPasswordAuthController extends AuthController {
  String? updatedPassword;

  @override
  AuthSessionState build() => const AuthSessionState(isPasswordRecovery: true);

  @override
  Future<bool> updatePassword(String newPassword) async {
    updatedPassword = newPassword;
    state = state.copyWith(isLoading: false, isPasswordRecovery: false);
    return true;
  }
}
