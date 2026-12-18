import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/api_client.dart';

class UserSession {
  const UserSession({
    required this.token,
    required this.username,
    required this.role,
  });
  final String token;
  final String username;
  final String role;
  factory UserSession.fromJson(Map<String, dynamic> json, String token) =>
      UserSession(
        token: token,
        username: json['username'] as String? ?? 'User',
        role: json['role'] as String? ?? 'authenticated',
      );
}

final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);
final authControllerProvider =
    AsyncNotifierProvider<AuthController, UserSession?>(AuthController.new);

class AuthController extends AsyncNotifier<UserSession?> {
  static const _tokenKey = 'food_machine.session';
  @override
  Future<UserSession?> build() async {
    final storage = ref.read(secureStorageProvider);
    final token = await storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    try {
      final me = await ref
          .read(apiClientProvider)
          .get('/auth/me', token: token);
      return UserSession.fromJson(me['user'] as Map<String, dynamic>, token);
    } catch (error) {
      if (error is ApiException && error.statusCode == 401) {
        await storage.delete(key: _tokenKey);
        return null;
      }
      return UserSession(
        token: token,
        username: 'Operator',
        role: 'authenticated',
      );
    }
  }

  Future<void> login(String username, String password) async {
    final result = await AsyncValue.guard(() async {
      final response = await ref.read(apiClientProvider).post('/auth/login', {
        'username': username,
        'password': password,
      });
      final token = response['token'] as String?;
      final user = response['user'] as Map<String, dynamic>?;
      if (token == null || user == null) {
        throw const ApiException(
          'The service returned an incomplete sign-in response.',
        );
      }
      await ref.read(secureStorageProvider).write(key: _tokenKey, value: token);
      return UserSession.fromJson(user, token);
    });
    if (result.hasError) {
      Error.throwWithStackTrace(result.error!, result.stackTrace!);
    }
    state = result;
  }

  Future<void> logout() async {
    final current = state.value;
    await ref.read(secureStorageProvider).delete(key: _tokenKey);
    state = const AsyncData(null);
    if (current != null) unawaited(_revokeSession(current.token));
  }

  Future<void> _revokeSession(String token) async {
    try {
      await ref
          .read(apiClientProvider)
          .post('/auth/logout', const {}, token: token);
    } catch (_) {
      /* Local logout is complete; server revocation is best-effort. */
    }
  }

  Future<void> expireSession() async {
    try {
      await ref.read(secureStorageProvider).delete(key: _tokenKey);
    } finally {
      state = const AsyncData(null);
    }
  }
}
