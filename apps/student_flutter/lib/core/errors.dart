import 'dart:convert';

/// Stable, user-presentable failure with a server-defined [code].
class ApiFailure implements Exception {
  const ApiFailure(this.code, this.message, [this.details = const {}]);

  final String code;
  final String message;
  final Map<String, dynamic> details;

  bool get isNetwork => code == 'NETWORK';
  bool get isExpired => code == 'ATTEMPT_EXPIRED' || code == 'ATTEMPT_NOT_ACTIVE';

  /// Server functions raise `message = CODE` with JSON `details`, or return
  /// `{ok:false, error:{code,message,details}}` envelopes.
  static ApiFailure fromServer({String? message, String? details, String? pgCode}) {
    final m = message ?? '';
    final code = RegExp(r'^[A-Z][A-Z_]+$').hasMatch(m)
        ? m
        : pgCode == '42501'
        ? 'FORBIDDEN'
        : 'SERVER_ERROR';
    Map<String, dynamic> d = const {};
    if (details != null && details.isNotEmpty) {
      try {
        final parsed = jsonDecode(details);
        if (parsed is Map<String, dynamic>) d = parsed;
      } catch (_) {}
    }
    return ApiFailure(code, code == 'SERVER_ERROR' ? 'Unexpected server error' : code, d);
  }

  static ApiFailure? fromEnvelope(Object? data) {
    if (data is Map && data['ok'] == false && data['error'] is Map) {
      final e = data['error'] as Map;
      return ApiFailure('${e['code']}', '${e['message'] ?? e['code']}', (e['details'] is Map) ? Map<String, dynamic>.from(e['details'] as Map) : const {});
    }
    return null;
  }

  @override
  String toString() => 'ApiFailure($code: $message)';
}
