import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_machine_app/src/data/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('authenticated 401 triggers local session expiry', () async {
    var expiryCalled = false;
    final client =
        ApiClient(
            MockClient(
              (_) async => http.Response(
                jsonEncode({'error': 'Session expired'}),
                401,
                headers: {'content-type': 'application/json'},
              ),
            ),
          )
          ..onUnauthorized = () async {
            expiryCalled = true;
          };

    await expectLater(
      client.get('/protected', token: 'expired-session'),
      throwsA(isA<ApiException>()),
    );
    expect(expiryCalled, isTrue);
  });

  test('public 401 does not expire a session', () async {
    var expiryCalled = false;
    final client =
        ApiClient(
            MockClient(
              (_) async => http.Response(
                jsonEncode({'error': 'Invalid credentials'}),
                401,
                headers: {'content-type': 'application/json'},
              ),
            ),
          )
          ..onUnauthorized = () async {
            expiryCalled = true;
          };

    await expectLater(
      client.post('/auth/login', {'username': 'operator', 'password': 'bad'}),
      throwsA(isA<ApiException>()),
    );
    expect(expiryCalled, isFalse);
  });
}
