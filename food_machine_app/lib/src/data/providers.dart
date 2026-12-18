import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import 'api_client.dart';

final healthProvider = StreamProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async* {
  final client = ref.read(apiClientProvider);
  while (true) {
    try {
      yield await client.get('/health');
    } catch (_) {
      yield {
        'backend': 'unavailable',
        'database': 'unknown',
        'mqtt': 'unknown',
        'machine': 'unknown',
        'control_enabled': false,
      };
    }
    await Future<void>.delayed(const Duration(seconds: 10));
  }
});
final selectedMachineProvider =
    NotifierProvider<SelectedMachineController, String?>(
      SelectedMachineController.new,
    );

class SelectedMachineController extends Notifier<String?> {
  @override
  String? build() => null;
  void select(String? machineId) => state = machineId;
}

final machinesProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final session = ref.watch(authControllerProvider).value;
  if (session == null) return const [];
  final result = await ref
      .read(apiClientProvider)
      .get('/machines', token: session.token);
  if (ref.read(authControllerProvider).value?.token != session.token) {
    return const [];
  }
  return (result['items'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .toList();
});
final foodsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final session = ref.watch(authControllerProvider).value;
  if (session == null) return const [];
  final result = await ref
      .read(apiClientProvider)
      .get('/foods', token: session.token);
  if (ref.read(authControllerProvider).value?.token != session.token) {
    return const [];
  }
  return (result['items'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .toList();
});
final historyProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final session = ref.watch(authControllerProvider).value;
  if (session == null) return const [];
  final result = await ref
      .read(apiClientProvider)
      .get('/preparations?limit=50&offset=0', token: session.token);
  if (ref.read(authControllerProvider).value?.token != session.token) {
    return const [];
  }
  return (result['items'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .toList();
});
final eventsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final session = ref.watch(authControllerProvider).value;
  if (session == null) return const [];
  final result = await ref
      .read(apiClientProvider)
      .get('/events', token: session.token);
  if (ref.read(authControllerProvider).value?.token != session.token) {
    return const [];
  }
  return (result['items'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .toList();
});
final activePreparationProvider = FutureProvider<Map<String, dynamic>?>((
  ref,
) async {
  final session = ref.watch(authControllerProvider).value;
  if (session == null) return null;
  final result = await ref
      .read(apiClientProvider)
      .get('/preparations/active', token: session.token);
  if (ref.read(authControllerProvider).value?.token != session.token) {
    return null;
  }
  final items = (result['items'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .toList();
  return items.isEmpty ? null : items.first;
});
