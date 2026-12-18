import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../auth/auth_controller.dart';
import '../data/api_client.dart';
import '../data/providers.dart';
import '../data/theme_controller.dart';

part 'active_preparation_screen.dart';
part 'dashboard_screen.dart';
part 'food_screen.dart';
part 'history_screen.dart';
part 'machines_screen.dart';
part 'notifications_screen.dart';
part 'screen_components.dart';
part 'settings_screen.dart';

String formatStatus(Object? value) {
  final raw = value?.toString().trim();
  if (raw == null || raw.isEmpty || raw == 'unknown') return 'Unknown';
  return switch (raw) {
    'ok' => 'Healthy',
    'not_configured' => 'Not configured',
    'invalid_configuration' => 'Invalid configuration',
    'connection_failed' => 'Connection failed',
    'connecting' => 'Connecting',
    'connected' => 'Connected',
    'disconnected' => 'Disconnected',
    'unavailable' => 'Unavailable',
    _ => raw.replaceAll('_', ' '),
  };
}
