import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';

/// Calls a Postgres RPC and normalises every failure into [ApiFailure].
Future<Map<String, dynamic>> callRpc(SupabaseClient client, String fn, [Map<String, dynamic>? params]) async {
  final Object? data;
  try {
    data = await client.rpc(fn, params: params).timeout(const Duration(seconds: 20));
  } on PostgrestException catch (e) {
    throw ApiFailure.fromServer(message: e.message, details: e.details?.toString(), pgCode: e.code);
  } on SocketException {
    throw const ApiFailure('NETWORK', 'No connection');
  } on TimeoutException {
    throw const ApiFailure('NETWORK', 'The server did not respond in time');
  } on HttpException {
    throw const ApiFailure('NETWORK', 'Network error');
  } on AuthException {
    throw const ApiFailure('UNAUTHORIZED', 'Please sign in again');
  } catch (e) {
    if ('$e'.contains('ClientException') || '$e'.contains('SocketException')) {
      throw const ApiFailure('NETWORK', 'Network error');
    }
    rethrow;
  }
  final failure = ApiFailure.fromEnvelope(data);
  if (failure != null) throw failure;
  if (data is Map) return Map<String, dynamic>.from(data);
  return {'value': data};
}

/// Wraps table queries with the same error normalisation.
Future<T> guardQuery<T>(Future<T> Function() run) async {
  try {
    return await run().timeout(const Duration(seconds: 20));
  } on PostgrestException catch (e) {
    throw ApiFailure.fromServer(message: e.message, details: e.details?.toString(), pgCode: e.code);
  } on SocketException {
    throw const ApiFailure('NETWORK', 'No connection');
  } on TimeoutException {
    throw const ApiFailure('NETWORK', 'The server did not respond in time');
  }
}
