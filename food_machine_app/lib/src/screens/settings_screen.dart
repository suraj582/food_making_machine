part of 'content_screens.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final themeMode = ref.watch(themeModeProvider);
    final health = ref.watch(healthProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Settings',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Application',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              const _KeyValue(label: 'Version', value: '0.1.0'),
              const SizedBox(height: 16),
              Text(
                'Appearance',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              themeMode.when(
                data: (mode) => SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Dark'),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      ref
                          .read(themeModeProvider.notifier)
                          .setThemeMode(selection.first);
                    }
                  },
                ),
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => Text(
                  'Theme preference is unavailable.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _KeyValue(
                label: 'Backend endpoint',
                value: 'Configured at build time',
              ),
              _KeyValue(
                label: 'Broker status',
                value: health.when(
                  data: (status) => formatStatus(status['mqtt']),
                  error: (_, _) => 'Unknown',
                  loading: () => 'Checking…',
                ),
              ),
              const _KeyValue(
                label: 'Machine protocol',
                value: 'Pending vendor confirmation',
              ),
              const SizedBox(height: 16),
              const Divider(),
              _KeyValue(
                label: 'Signed in as',
                value: user?.username ?? 'Unknown',
              ),
              _KeyValue(
                label: 'Role',
                value: switch (user?.role) {
                  'admin' => 'Admin',
                  'operator' => 'Operator',
                  _ => 'Unknown',
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: user == null
                    ? null
                    : () => _changePassword(context, ref, user.token),
                icon: const Icon(Icons.password_outlined),
                label: const Text('Change password'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).logout(),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _changePassword(
  BuildContext context,
  WidgetRef ref,
  String token,
) async {
  final current = TextEditingController();
  final replacement = TextEditingController();
  final confirmation = TextEditingController();
  final formKey = GlobalKey<FormState>();
  try {
    final submit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change password'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: current,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Current password',
                  ),
                  validator: (value) => value == null || value.isEmpty
                      ? 'Enter your current password'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: replacement,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New password'),
                  validator: (value) => value == null || value.length < 12
                      ? 'Use at least 12 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirmation,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm new password',
                  ),
                  validator: (value) => value != replacement.text
                      ? 'Passwords do not match'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Update password'),
          ),
        ],
      ),
    );
    if (submit != true || !context.mounted) return;
    try {
      await ref.read(apiClientProvider).post('/auth/change-password', {
        'current_password': current.text,
        'new_password': replacement.text,
      }, token: token);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Password updated. Other sessions have been signed out.',
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  } finally {
    current.clear();
    replacement.clear();
    confirmation.clear();
    current.dispose();
    replacement.dispose();
    confirmation.dispose();
  }
}
