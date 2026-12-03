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

class AuthSessionState {
  const AuthSessionState({
    this.user,
    this.profile,
    this.isLoading = false,
    this.errorMessage,
  });

  final User? user;
  final UserProfile? profile;
  final bool isLoading;
  final String? errorMessage;

  bool get isAuthenticated => user != null;
  UserRole get role => profile?.role ?? UserRole.customer;
  bool get isCustomer => role == UserRole.customer;

  AuthSessionState copyWith({
    User? user,
    UserProfile? profile,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthSessionState(
      user: user ?? this.user,
      profile: profile ?? this.profile,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (AppConfig.supabaseAnonKey.isEmpty) return null;
  return Supabase.instance.client;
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
      if (session?.user == null) {
        state = const AuthSessionState(isLoading: false);
      } else {
        _loadProfile(session!.user);
      }
    });

    ref.onDispose(subscription.cancel);

    final currentUser = client.auth.currentUser;
    if (currentUser != null) {
      Future.microtask(() => _loadProfile(currentUser));
      return AuthSessionState(user: currentUser, isLoading: true);
    }

    return const AuthSessionState(isLoading: false);
  }

  Future<void> _loadProfile(User user) async {
    final client = _client;
    if (client == null) return;

    state = AuthSessionState(user: user, isLoading: true);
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
    if (message.contains('socketexception') ||
        message.contains('network') ||
        message.contains('connection')) {
      return 'We couldn’t connect to the bakery. Check your internet connection and try again.';
    }
    return 'We couldn’t complete that request. Please check your details and try again.';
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
      );
      return false;
    }
  }

  Future<({bool ok, bool needsEmailConfirmation})> signUp({
    required String username,
    required String email,
    required String password,
    String? phone,
    String? address,
  }) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'Missing Supabase configuration.');
      return (ok: false, needsEmailConfirmation: false);
    }

    state = const AuthSessionState(isLoading: true);
    try {
      final response = await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'username': username.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          if (address != null && address.trim().isNotEmpty)
            'address': address.trim(),
        },
      );

      if (response.session != null && response.user != null) {
        await _loadProfile(response.user!);
        return (ok: true, needsEmailConfirmation: false);
      }

      state = state.copyWith(isLoading: false, clearError: true);
      return (ok: true, needsEmailConfirmation: true);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(e),
      );
      return (ok: false, needsEmailConfirmation: false);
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

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final data = await client
          .from('profiles')
          .update({
            'username': username.trim(),
            'phone': phone.trim().isEmpty ? null : phone.trim(),
            'address': address.trim().isEmpty ? null : address.trim(),
          })
          .eq('id', user.id)
          .select('id, username, role, phone, address')
          .single();
      state = state.copyWith(
        profile: UserProfile.fromMap(data, email: user.email ?? ''),
        isLoading: false,
        clearError: true,
      );
      return true;
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyAuthError(error),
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
