import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'errors.dart';

/// Authentication via Supabase Auth (email OTP). No passwords are handled or
/// stored by the app.
/// Deep link Supabase redirects to after Google sign-in. Must match the
/// intent-filter in AndroidManifest.xml and Auth → URL configuration.
const kAuthRedirectUrl = 'app.ukexamprep.student://login-callback';

abstract class AuthService {
  String? get userId;

  /// Opens Google sign-in (sign-up happens automatically on first use).
  /// Completes when the browser is launched; the session arrives via the deep link.
  Future<void> signInWithGoogle();
  Stream<String?> get userIdChanges;
  Future<void> sendEmailCode(String email);
  Future<void> verifyEmailCode(String email, String code);
  Future<void> signOut();
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._c);
  final SupabaseClient _c;

  @override
  String? get userId => _c.auth.currentUser?.id;

  @override
  Stream<String?> get userIdChanges => _c.auth.onAuthStateChange.map((s) => s.session?.user.id);

  @override
  Future<void> signInWithGoogle() async {
    try {
      final launched = await _c.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kAuthRedirectUrl,
        authScreenLaunchMode: LaunchMode.externalApplication,
        queryParams: const {'prompt': 'select_account'},
      );
      if (!launched) throw const ApiFailure('AUTH_ERROR', 'Could not open Google sign-in');
    } on AuthException catch (e) {
      throw ApiFailure('AUTH_ERROR', e.message);
    }
  }

  @override
  Future<void> sendEmailCode(String email) async {
    try {
      // The email contains a sign-in link; it returns to the app via the deep link
      // (PKCE, so it must be opened on this phone). A 6-digit code is also accepted
      // when the project's email template includes {{ .Token }} (custom SMTP).
      await _c.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true, emailRedirectTo: kAuthRedirectUrl);
    } on AuthException catch (e) {
      throw ApiFailure('AUTH_ERROR', e.message);
    }
  }

  @override
  Future<void> verifyEmailCode(String email, String code) async {
    try {
      await _c.auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.email);
    } on AuthException catch (e) {
      throw ApiFailure('AUTH_ERROR', e.message);
    }
  }

  @override
  Future<void> signOut() => _c.auth.signOut();
}
