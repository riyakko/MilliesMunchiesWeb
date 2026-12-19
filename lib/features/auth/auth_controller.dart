import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/app_config.dart';

enum UserRole {
  customer,
  staff,
  admin;

  static UserRole fromString(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'admin':
        return UserRole.admin;
      case 'staff':
        return UserRole.staff;
      case 'customer':
      default:
        return UserRole.customer;
    }
  }

  String get label {
    switch (this) {
      case UserRole.admin:
        return 'Admin';
      case UserRole.staff:
        return 'Staff';
      case UserRole.customer:
        return 'Customer';
    }
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.role,
    this.email = '',
    this.phone,
    this.address,
  });

  final String id;
  final String username;
  final UserRole role;
  final String email;
  final String? phone;
  final String? address;

  bool get isStaffOrAdmin => role == UserRole.staff || role == UserRole.admin;
  bool get isAdmin => role == UserRole.admin;

  factory UserProfile.fromMap(Map<String, dynamic> map, {String email = ''}) {
    return UserProfile(
      id: map['id'] as String,
      username: (map['username'] as String?) ?? email.split('@').first,
      role: UserRole.fromString(map['role'] as String?),
      email: email,
      phone: map['phone'] as String?,
      address: map['address'] as String?,
    );
  }
}

class UsernameAvailability {
  const UsernameAvailability({
    required this.available,
    this.suggestions = const [],
    this.verifiedByServer = false,
  });

  final bool available;
  final List<String> suggestions;
  final bool verifiedByServer;
}

class PhoneAvailability {
  const PhoneAvailability({
    required this.available,
    this.normalized,
    this.verifiedByServer = false,
  });

  final bool available;
  final String? normalized;
  final bool verifiedByServer;
}

class AuthSessionState {
  const AuthSessionState({
    this.user,
    this.profile,
    this.isLoading = false,
    this.errorMessage,
    this.usernameSuggestions = const [],
    this.emailNotConfirmed = false,
    this.isPasswordRecovery = false,
  });

  final User? user;
  final UserProfile? profile;
  final bool isLoading;
  final String? errorMessage;
  final List<String> usernameSuggestions;
  final bool emailNotConfirmed;
  final bool isPasswordRecovery;

  bool get isAuthenticated => user != null;
  UserRole get role => profile?.role ?? UserRole.customer;
  bool get isCustomer => role == UserRole.customer;

  AuthSessionState copyWith({
    User? user,
    UserProfile? profile,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    List<String>? usernameSuggestions,
    bool clearUsernameSuggestions = false,
    bool? emailNotConfirmed,
    bool? isPasswordRecovery,
  }) {
    return AuthSessionState(
      user: user ?? this.user,
      profile: profile ?? this.profile,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      usernameSuggestions: clearUsernameSuggestions
          ? const []
          : (usernameSuggestions ?? this.usernameSuggestions),
      emailNotConfirmed: emailNotConfirmed ?? this.emailNotConfirmed,
      isPasswordRecovery: isPasswordRecovery ?? this.isPasswordRecovery,
    );
  }
}

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (AppConfig.supabaseAnonKey.isEmpty) return null;
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

final authControllerProvider =
    NotifierProvider<AuthController, AuthSessionState>(AuthController.new);

class AuthController extends Notifier<AuthSessionState> {
  SupabaseClient? get _client => ref.read(supabaseClientProvider);

  @override
  AuthSessionState build() {
    final client = _client;
    if (client == null) {
      return const AuthSessionState(
        errorMessage: 'Supabase is not configured. Pass SUPABASE_ANON_KEY.',
      );
    }

    final subscription = client.auth.onAuthStateChange.listen((data) {
      final session = data.session;
      if (data.event == AuthChangeEvent.passwordRecovery) {
        state = state.copyWith(
          user: session?.user,
          isLoading: false,
          isPasswordRecovery: true,
          clearError: true,
        );
        return;
      }
      if (session?.user == null) {
        state = const AuthSessionState(isLoading: false);
      } else {
        _loadProfile(session!.user);
      }
    });

    ref.onDispose(subscription.cancel);

    final isRecoveryRoute = kIsWeb &&
        (Uri.base.path == '/reset-password' ||
            Uri.base.fragment.contains('type=recovery') ||
            Uri.base.queryParameters['type'] == 'recovery');

    final currentUser = client.auth.currentUser;
    if (currentUser != null) {
      Future.microtask(() => _loadProfile(currentUser));
      return AuthSessionState(
        user: currentUser,
        isLoading: true,
        isPasswordRecovery: isRecoveryRoute,
      );
    }

    return AuthSessionState(
      isLoading: false,
      isPasswordRecovery: isRecoveryRoute,
    );
  }

  Future<void> _loadProfile(User user) async {
    final client = _client;
    if (client == null) return;

    final preserveRecovery = state.isPasswordRecovery;
    state = AuthSessionState(
      user: user,
      isLoading: true,
      isPasswordRecovery: preserveRecovery,
    );
    try {
      final data = await client
          .from('profiles')
          .select('id, username, role, phone, address')
          .eq('id', user.id)
          .maybeSingle();

      final email = user.email ?? '';
      final profile = data != null
          ? UserProfile.fromMap(data, email: email)
          : UserProfile(
              id: user.id,
              username: (user.userMetadata?['username'] as String?) ??
                  email.split('@').first,
              role: UserRole.customer,
              email: email,
              phone: user.userMetadata?['phone'] as String?,
              address: user.userMetadata?['address'] as String?,
            );

      state = state.copyWith(
        user: user,
        profile: profile,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        user: user,
        isLoading: false,
        errorMessage:
            'Your account details could not be loaded. Please try again.',
      );
    }
  }

  String _friendlyAuthError(Object error) {
    final message = error is AuthException
        ? error.message.toLowerCase()
        : error.toString().toLowerCase();

    if (message.contains('invalid login credentials') ||
        message.contains('invalid email or password')) {
      return 'That email or password doesn’t look right. Please try again.';
    }
    if (message.contains('email not confirmed')) {
      return 'Please confirm your email address before signing in.';
    }
    if (message.contains('already registered') ||
        message.contains('user already exists') ||
        message.contains('duplicate key')) {
      return 'That email or username is already in use. Try signing in instead.';
    }
    if (message.contains('password') && message.contains('weak')) {
      return 'Choose a stronger password with at least 10 characters, including an uppercase letter, a lowercase letter, and a number.';
    }
    if (message.contains('rate limit') ||
        message.contains('too many requests') ||
        message.contains('429') ||
        message.contains('only request this after')) {
      return 'Too many email requests right now. Please wait a minute and try again.';
    }
    if (message.contains('socketexception') ||
        message.contains('network') ||
        message.contains('connection')) {
      return 'We couldn’t connect to the bakery. Check your internet connection and try again.';
    }
    return 'We couldn’t complete that request. Please check your details and try again.';
  }

  bool _isEmailAlreadyRegisteredError(Object error) {
    final message = error is AuthException
        ? error.message.toLowerCase()
        : error.toString().toLowerCase();
    return message.contains('already registered') ||
        message.contains('user already exists');
  }

  bool _isUsernameTakenError(Object error) {
    final message = error is AuthException
        ? error.message.toLowerCase()
        : error is PostgrestException
            ? '${error.message} ${error.details ?? ''}'.toLowerCase()
            : error.toString().toLowerCase();
    if (message.contains('profiles_phone_key')) return false;
    return message.contains('profiles_username_key') ||
        message.contains('duplicate key') ||
        message.contains('database error saving new user');
  }

  bool _isPhoneTakenError(Object error) {
    final message = error is AuthException
        ? error.message.toLowerCase()
        : error is PostgrestException
            ? '${error.message} ${error.details ?? ''}'.toLowerCase()
            : error.toString().toLowerCase();
    return message.contains('profiles_phone_key');
  }

  /// Mirrors `public.normalize_phone_number` in Postgres so PH mobile numbers
  /// like `0917 123 4567`, `0917-123-4567`, `639171234567`, and `+639171234567`
  /// all canonicalize to `+639171234567`.
  static String? normalizePhoneNumber(String? rawPhone) {
    final digits = (rawPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    if (RegExp(r'^09[0-9]{9}$').hasMatch(digits)) {
      return '+63${digits.substring(1)}';
    }
    if (RegExp(r'^639[0-9]{9}$').hasMatch(digits)) {
      return '+$digits';
    }
    if (RegExp(r'^9[0-9]{9}$').hasMatch(digits)) {
      return '+63$digits';
    }
    return '+$digits';
  }

  static bool isValidMobileNumber(String? rawPhone) {
    final normalized = normalizePhoneNumber(rawPhone);
    if (normalized == null) return false;
    // Standard PH mobile (+639XXXXXXXXX) or valid E.164 mobile (10-15 digits).
    return RegExp(r'^\+639[0-9]{9}$').hasMatch(normalized) ||
        RegExp(r'^\+[1-9][0-9]{9,14}$').hasMatch(normalized);
  }

  Future<PhoneAvailability> checkPhoneAvailability(String rawPhone) async {
    final normalized = normalizePhoneNumber(rawPhone);
    if (normalized == null || !isValidMobileNumber(rawPhone)) {
      return PhoneAvailability(available: false, normalized: normalized);
    }

    final client = _client;
    if (client == null) {
      return PhoneAvailability(available: true, normalized: normalized);
    }

    try {
      final result = await client.rpc<dynamic>(
        'check_phone_availability',
        params: {'p_phone': normalized},
      );
      if (result is Map) {
        return PhoneAvailability(
          available: result['available'] as bool? ?? true,
          normalized: (result['normalized'] as String?) ?? normalized,
          verifiedByServer: true,
        );
      }
    } catch (_) {
      // Fall back gracefully if the migration has not been pushed yet.
    }

    return PhoneAvailability(available: true, normalized: normalized);
  }

  static List<String> generateUsernameSuggestions(
    String rawUsername, {
    int count = 4,
  }) {
    final trimmed = rawUsername.trim();
    if (trimmed.isEmpty) return const [];
    final base = trimmed.length > 70 ? trimmed.substring(0, 70) : trimmed;
    const suffixes = ['2', '_ph', '_26', '_bakes', '7', '24', '99'];
    final results = <String>[];
    final seen = <String>{trimmed.toLowerCase()};
    for (final suffix in suffixes) {
      if (results.length >= count) break;
      final candidate = '$base$suffix';
      if (candidate.length <= 80 && seen.add(candidate.toLowerCase())) {
        results.add(candidate);
      }
    }
    return results;
  }

  Future<UsernameAvailability> checkUsernameAvailability(
    String rawUsername,
  ) async {
    final trimmed = rawUsername.trim();
    if (trimmed.length < 3 || trimmed.length > 80) {
      return const UsernameAvailability(available: false);
    }

    final client = _client;
    if (client == null) {
      return const UsernameAvailability(available: true);
    }

    try {
      final result = await client.rpc<dynamic>(
        'check_username_availability',
        params: {'p_username': trimmed},
      );
      if (result is Map) {
        final available = result['available'] as bool? ?? true;
        final rawSuggestions = (result['suggestions'] as List<dynamic>? ?? [])
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        return UsernameAvailability(
          available: available,
          suggestions: available
              ? const []
              : (rawSuggestions.isNotEmpty
                  ? rawSuggestions
                  : generateUsernameSuggestions(trimmed)),
          verifiedByServer: true,
        );
      }
    } catch (_) {
      // If the RPC has not been deployed yet on the target Supabase project,
      // fall back cleanly and rely on the unique constraint during submit.
    }

    return const UsernameAvailability(available: true);
  }

  static String? resolveRedirectUrl(String path) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final configured = AppConfig.appRedirectOrigin.trim();
    if (configured.isNotEmpty) {
      final base = configured.endsWith('/')
          ? configured.substring(0, configured.length - 1)
          : configured;
      return '$base$normalizedPath';
    }
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.isNotEmpty && origin != 'null') {
        return '$origin$normalizedPath';
      }
    }
    return null;
  }

  static bool isStrongPassword(String password) {
    return password.length >= 10 &&
        RegExp(r'[a-z]').hasMatch(password) &&
        RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[0-9]').hasMatch(password);
  }

  bool _isEmailNotConfirmedError(Object error) {
    final message = error is AuthException
        ? error.message.toLowerCase()
        : error.toString().toLowerCase();
    return message.contains('email not confirmed');
  }

  void clearError() {
    if (state.errorMessage != null ||
        state.usernameSuggestions.isNotEmpty ||
        state.emailNotConfirmed) {
      state = state.copyWith(
        clearError: true,
        clearUsernameSuggestions: true,
        emailNotConfirmed: false,
      );
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'Missing Supabase configuration.');
      return false;
    }

    state = const AuthSessionState(isLoading: true);
    try {
      final response = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.user != null) {
        await _loadProfile(response.user!);
        return true;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Sign in did not return a user.',
      );
      return false;
    } catch (e) {
      state = AuthSessionState(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
        emailNotConfirmed: _isEmailNotConfirmedError(e),
      );
      return false;
    }
  }

  Future<bool> resendConfirmationEmail(String email) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'Missing Supabase configuration.');
      return false;
    }

    final trimmedEmail = email.trim();
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await client.auth.resend(
        type: OtpType.signup,
        email: trimmedEmail,
        emailRedirectTo: resolveRedirectUrl('/login'),
      );
      state = state.copyWith(isLoading: false, clearError: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
      );
      return false;
    }
  }

  Future<bool> sendPasswordResetEmail(String email) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'Missing Supabase configuration.');
      return false;
    }

    final trimmedEmail = email.trim();
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await client.auth.resetPasswordForEmail(
        trimmedEmail,
        redirectTo: resolveRedirectUrl('/reset-password'),
      );
      state = state.copyWith(isLoading: false, clearError: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
      );
      return false;
    }
  }

  Future<bool> updatePassword(String newPassword) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'Missing Supabase configuration.');
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final response = await client.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      final user = response.user ?? client.auth.currentUser;
      if (user != null) {
        state = state.copyWith(isPasswordRecovery: false);
        await _loadProfile(user);
      } else {
        state = state.copyWith(
          isLoading: false,
          isPasswordRecovery: false,
          clearError: true,
        );
      }
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
      );
      return false;
    }
  }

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
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'Missing Supabase configuration.');
      return (
        ok: false,
        needsEmailConfirmation: false,
        emailAlreadyRegistered: false,
        usernameTaken: false,
        phoneAlreadyRegistered: false,
        usernameSuggestions: const <String>[],
      );
    }

    final trimmedUsername = username.trim();
    final trimmedEmail = email.trim();
    final normalizedPhone = normalizePhoneNumber(phone);
    state = const AuthSessionState(isLoading: true);

    final availability = await checkUsernameAvailability(trimmedUsername);
    if (!availability.available && availability.verifiedByServer) {
      final suggestions = availability.suggestions.isNotEmpty
          ? availability.suggestions
          : generateUsernameSuggestions(trimmedUsername);
      state = state.copyWith(
        isLoading: false,
        errorMessage:
            'Username "$trimmedUsername" is already taken. Try one of the available suggestions below.',
        usernameSuggestions: suggestions,
      );
      return (
        ok: false,
        needsEmailConfirmation: false,
        emailAlreadyRegistered: false,
        usernameTaken: true,
        phoneAlreadyRegistered: false,
        usernameSuggestions: suggestions,
      );
    }

    if (normalizedPhone != null) {
      final phoneAvailability = await checkPhoneAvailability(normalizedPhone);
      if (!phoneAvailability.available && phoneAvailability.verifiedByServer) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'That mobile number ($normalizedPhone) is already linked to an existing account. Log in instead.',
          clearUsernameSuggestions: true,
        );
        return (
          ok: false,
          needsEmailConfirmation: false,
          emailAlreadyRegistered: false,
          usernameTaken: false,
          phoneAlreadyRegistered: true,
          usernameSuggestions: const <String>[],
        );
      }
    }

    try {
      final response = await client.auth.signUp(
        email: trimmedEmail,
        password: password,
        emailRedirectTo: resolveRedirectUrl('/login'),
        data: {
          'username': trimmedUsername,
          if (normalizedPhone != null) 'phone': normalizedPhone,
          if (address != null && address.trim().isNotEmpty)
            'address': address.trim(),
        },
      );

      if (response.session != null && response.user != null) {
        await _loadProfile(response.user!);
        return (
          ok: true,
          needsEmailConfirmation: false,
          emailAlreadyRegistered: false,
          usernameTaken: false,
          phoneAlreadyRegistered: false,
          usernameSuggestions: const <String>[],
        );
      }

      // When email confirmation is enabled, Supabase returns a user with an
      // empty identities list instead of throwing an error if the email is
      // already registered.
      final identities = response.user?.identities;
      if (response.user != null && identities != null && identities.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'An account with $trimmedEmail is already registered. Log in instead.',
          clearUsernameSuggestions: true,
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

      state = state.copyWith(
        isLoading: false,
        clearError: true,
        clearUsernameSuggestions: true,
      );
      return (
        ok: true,
        needsEmailConfirmation: true,
        emailAlreadyRegistered: false,
        usernameTaken: false,
        phoneAlreadyRegistered: false,
        usernameSuggestions: const <String>[],
      );
    } catch (e) {
      final emailExists = _isEmailAlreadyRegisteredError(e);
      if (emailExists) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'An account with $trimmedEmail is already registered. Log in instead.',
          clearUsernameSuggestions: true,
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

      if (_isPhoneTakenError(e)) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'That mobile number is already linked to an existing account. Log in instead.',
          clearUsernameSuggestions: true,
        );
        return (
          ok: false,
          needsEmailConfirmation: false,
          emailAlreadyRegistered: false,
          usernameTaken: false,
          phoneAlreadyRegistered: true,
          usernameSuggestions: const <String>[],
        );
      }

      final usernameTaken = _isUsernameTakenError(e);
      if (usernameTaken) {
        final suggestions = generateUsernameSuggestions(trimmedUsername);
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Username "$trimmedUsername" is already taken. Try one of the suggestions below.',
          usernameSuggestions: suggestions,
        );
        return (
          ok: false,
          needsEmailConfirmation: false,
          emailAlreadyRegistered: false,
          usernameTaken: true,
          phoneAlreadyRegistered: false,
          usernameSuggestions: suggestions,
        );
      }

      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
        clearUsernameSuggestions: true,
      );
      return (
        ok: false,
        needsEmailConfirmation: false,
        emailAlreadyRegistered: false,
        usernameTaken: false,
        phoneAlreadyRegistered: false,
        usernameSuggestions: const <String>[],
      );
    }
  }

  Future<bool> updateProfile({
    required String username,
    required String phone,
    required String address,
  }) async {
    final client = _client;
    final user = state.user;
    if (client == null || user == null) {
      state = state.copyWith(
        errorMessage: 'Sign in before updating your profile.',
      );
      return false;
    }

    final trimmedUsername = username.trim();
    final normalizedPhone = normalizePhoneNumber(phone);
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearUsernameSuggestions: true,
    );

    final currentUsername = state.profile?.username.trim() ?? '';
    if (trimmedUsername.toLowerCase() != currentUsername.toLowerCase()) {
      final availability = await checkUsernameAvailability(trimmedUsername);
      if (!availability.available && availability.verifiedByServer) {
        final suggestions = availability.suggestions.isNotEmpty
            ? availability.suggestions
            : generateUsernameSuggestions(trimmedUsername);
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Username "$trimmedUsername" is already taken. Try one of the available suggestions below.',
          usernameSuggestions: suggestions,
        );
        return false;
      }
    }

    final currentPhone = normalizePhoneNumber(state.profile?.phone);
    if (normalizedPhone != null && normalizedPhone != currentPhone) {
      final phoneAvailability = await checkPhoneAvailability(normalizedPhone);
      if (!phoneAvailability.available && phoneAvailability.verifiedByServer) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'That mobile number ($normalizedPhone) is already linked to another account.',
          clearUsernameSuggestions: true,
        );
        return false;
      }
    }

    try {
      final data = await client
          .from('profiles')
          .update({
            'username': trimmedUsername,
            'phone': normalizedPhone,
            'address': address.trim().isEmpty ? null : address.trim(),
          })
          .eq('id', user.id)
          .select('id, username, role, phone, address')
          .single();
      state = state.copyWith(
        profile: UserProfile.fromMap(data, email: user.email ?? ''),
        isLoading: false,
        clearError: true,
        clearUsernameSuggestions: true,
      );
      return true;
    } catch (error) {
      if (_isPhoneTakenError(error)) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'That mobile number is already linked to another account.',
          clearUsernameSuggestions: true,
        );
        return false;
      }
      if (_isUsernameTakenError(error)) {
        final suggestions = generateUsernameSuggestions(trimmedUsername);
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Username "$trimmedUsername" is already taken. Try one of the suggestions below.',
          usernameSuggestions: suggestions,
        );
        return false;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(error),
        clearUsernameSuggestions: true,
      );
      return false;
    }
  }

  Future<void> signOut() async {
    final client = _client;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await client?.auth.signOut();
      state = const AuthSessionState(isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
      );
    }
  }
}
