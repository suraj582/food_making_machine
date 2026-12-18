import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth/auth_controller.dart';
import 'data/api_client.dart';
import 'data/theme_controller.dart';
import 'screens/login_screen.dart';
import 'screens/shell_screen.dart';
import 'theme.dart';

class FoodMachineApp extends ConsumerWidget {
  const FoodMachineApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.read(apiClientProvider).onUnauthorized = () {
      if (ref.read(authControllerProvider).value == null) {
        return Future<void>.value();
      }
      return ref.read(authControllerProvider.notifier).expireSession();
    };
    final session = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeProvider).value ?? ThemeMode.light;
    return MaterialApp(
      title: 'Food Machine',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildTheme(brightness: Brightness.dark),
      themeMode: themeMode,
      home: session.when(
        loading: () => const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.blender_outlined,
                  size: 58,
                  color: Color(0xff087f70),
                ),
                SizedBox(height: 16),
                Text(
                  'Food Machine',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 24),
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Checking saved session…'),
              ],
            ),
          ),
        ),
        error: (error, _) => Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Could not initialize the application: $error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        data: (user) => user == null
            ? const LoginScreen()
            : ShellScreen(key: ValueKey(user.token)),
      ),
    );
  }
}
