import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

const apiBaseUrl = String.fromEnvironment(
  'FOOD_MACHINE_API',
  defaultValue: 'http://127.0.0.1:8080/api/v1',
);
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return ApiClient(client);
});

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this._client);
  final http.Client _client;
  Future<void> Function()? onUnauthorized;
  Uri _uri(String path) => Uri.parse(apiBaseUrl + path);
  Future<Map<String, dynamic>> get(String path, {String? token}) async {
    final response = await _client
        .get(_uri(path), headers: _headers(token))
        .timeout(const Duration(seconds: 8));
    return _decode(response, token: token);
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    final response = await _client
        .post(_uri(path), headers: _headers(token), body: jsonEncode(body))
        .timeout(const Duration(seconds: 8));
    return _decode(response, token: token);
  }

  Map<String, String> _headers(String? token) => {
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
  Future<Map<String, dynamic>> _decode(
    http.Response response, {
    String? token,
  }) async {
    if (response.statusCode == 401 && token != null) {
      await onUnauthorized?.call();
    }
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'The service returned an invalid response.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        (body['error'] as String?) ??
            'Request failed (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return body;
  }
}
