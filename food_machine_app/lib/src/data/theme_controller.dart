import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';

final themeModeProvider = AsyncNotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends AsyncNotifier<ThemeMode> {
  static const _storageKey = 'food_machine.theme_mode';

  @override
  Future<ThemeMode> build() async {
    final saved = await ref.read(secureStorageProvider).read(key: _storageKey);
    return saved == ThemeMode.dark.name ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode != ThemeMode.light && mode != ThemeMode.dark) return;
    state = AsyncData(mode);
    try {
      await ref
          .read(secureStorageProvider)
          .write(key: _storageKey, value: mode.name);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
    }
  }
}
