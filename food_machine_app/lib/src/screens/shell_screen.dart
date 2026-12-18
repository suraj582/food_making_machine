import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import 'content_screens.dart';

enum AppSection {
  dashboard,
  machines,
  food,
  preparation,
  history,
  notifications,
  settings,
}

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});
  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  AppSection section = AppSection.dashboard;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final destinations = const [
      (AppSection.dashboard, 'Overview', Icons.space_dashboard_outlined),
      (AppSection.machines, 'Machines', Icons.precision_manufacturing_outlined),
      (AppSection.food, 'Food menu', Icons.restaurant_menu_outlined),
      (
        AppSection.preparation,
        'Live prep',
        Icons.local_fire_department_outlined,
      ),
      (AppSection.history, 'History', Icons.history),
      (AppSection.notifications, 'Events', Icons.notifications_none),
      (AppSection.settings, 'Settings', Icons.settings_outlined),
    ];
    final selected = destinations.indexWhere((item) => item.$1 == section);
    final page = switch (section) {
      AppSection.dashboard => const DashboardScreen(),
      AppSection.machines => const MachinesScreen(),
      AppSection.food => const FoodScreen(),
      AppSection.preparation => const ActivePreparationScreen(),
      AppSection.history => const HistoryScreen(),
      AppSection.notifications => const NotificationsScreen(),
      AppSection.settings => const SettingsScreen(),
    };
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (!compact)
              NavigationRail(
                selectedIndex: selected,
                onDestinationSelected: (index) =>
                    setState(() => section = destinations[index].$1),
                labelType: NavigationRailLabelType.all,
                leading: const Padding(
                  padding: EdgeInsets.fromLTRB(8, 16, 8, 24),
                  child: CircleAvatar(
                    backgroundColor: Color(0xffe4f3ef),
                    child: Icon(
                      Icons.blender_outlined,
                      color: Color(0xff087f70),
                    ),
                  ),
                ),
                destinations: destinations
                    .map(
                      (item) => NavigationRailDestination(
                        icon: Icon(item.$3),
                        label: Text(item.$2),
                      ),
                    )
                    .toList(),
              ),
            if (!compact) const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                children: [
                  _TopBar(title: destinations[selected].$2),
                  Expanded(child: page),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: compact
          ? NavigationBar(
              selectedIndex: selected,
              onDestinationSelected: (index) =>
                  setState(() => section = destinations[index].$1),
              destinations: destinations
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.$3),
                      label: item.$2,
                    ),
                  )
                  .toList(),
            )
          : null,
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.title});
  final String title;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    const demoMode = bool.fromEnvironment('FOOD_MACHINE_DEMO_MODE');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          if (demoMode) ...[
            const Chip(
              avatar: Icon(Icons.science_outlined, size: 17),
              label: Text('DEMO DATA'),
            ),
            const SizedBox(width: 8),
          ],
          const Chip(
            avatar: Icon(Icons.shield_outlined, size: 17),
            label: Text('Control locked'),
          ),
          const SizedBox(width: 12),
          if (user != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(user.username, style: Theme.of(context).textTheme.bodyMedium),
                Text(
                  user.role == 'admin' ? 'Admin' : 'Operator',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
