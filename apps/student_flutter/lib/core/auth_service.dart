import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'errors.dart';

/// Authentication via Supabase Auth (email OTP). No passwords are handled or
/// stored by the app.
abstract class AuthService {
  String? get userId;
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
  Future<void> sendEmailCode(String email) async {
    try {
      await _c.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);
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
