import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_machine_app/src/auth/auth_controller.dart';
import 'package:food_machine_app/src/data/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'logout clears the local session without waiting for the backend',
    () async {
      const token = 'session-token';
      FlutterSecureStorage.setMockInitialValues({
        'food_machine.session': token,
      });
      final logoutResponse = Completer<http.Response>();
      final client = ApiClient(
        MockClient((request) async {
          if (request.url.path.endsWith('/auth/me')) {
            return http.Response(
              jsonEncode({
                'user': {'username': 'operator', 'role': 'operator'},
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/auth/logout')) {
            return logoutResponse.future;
          }
          return http.Response('{}', 404);
        }),
      );
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);

      expect(
        (await container.read(authControllerProvider.future))?.username,
        'operator',
      );

      await container
          .read(authControllerProvider.notifier)
          .logout()
          .timeout(const Duration(milliseconds: 250));

      expect(container.read(authControllerProvider).value, isNull);
      expect(
        await const FlutterSecureStorage().read(key: 'food_machine.session'),
        isNull,
      );

      logoutResponse.complete(http.Response('{}', 200));
      await Future<void>.delayed(Duration.zero);
    },
  );

}
