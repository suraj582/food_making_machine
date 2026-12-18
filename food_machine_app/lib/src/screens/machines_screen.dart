part of 'content_screens.dart';

class MachinesScreen extends ConsumerStatefulWidget {
  const MachinesScreen({super.key});
  @override
  ConsumerState<MachinesScreen> createState() => _MachinesScreenState();
}

class _MachinesScreenState extends ConsumerState<MachinesScreen> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final machines = ref.watch(machinesProvider);
    final selected = ref.watch(selectedMachineProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Machines',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(machinesProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Choose an authorized configured machine. Status remains unknown until verified telemetry is available.',
        ),
        const SizedBox(height: 18),
        TextField(
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: const InputDecoration(
            labelText: 'Search machines',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 16),
        machines.when(
          loading: () =>
              const _Panel(child: Center(child: CircularProgressIndicator())),
          error: (error, _) => _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Machines unavailable',
              detail: error.toString(),
              action: TextButton(
                onPressed: () => ref.invalidate(machinesProvider),
                child: const Text('Retry'),
              ),
            ),
          ),
          data: (items) {
            final visible = items
                .where(
                  (item) =>
                      (item['name'] as String? ?? '').toLowerCase().contains(
                        _query,
                      ) ||
                      (item['machine_id'] as String? ?? '')
                          .toLowerCase()
                          .contains(_query) ||
                      (item['serial_number'] as String? ?? '')
                          .toLowerCase()
                          .contains(_query),
                )
                .toList();
            if (visible.isEmpty) {
              return const _Panel(
                child: _MessageState(
                  icon: Icons.precision_manufacturing_outlined,
                  title: 'No matching machine',
                  detail: 'Machine records are added through the approved backend configuration.',
                ),
              );
            }
            return _Panel(
              child: Column(
                children: visible.map((machine) {
                  final id = machine['machine_id'] as String? ?? '';
                  return ListTile(
                    selected: selected == id,
                    onTap: () {
                      ref.read(selectedMachineProvider.notifier).select(id);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Selected ${machine['name'] as String? ?? 'machine'}',
                          ),
                        ),
                      );
                    },
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xffe4f3ef),
                      child: Icon(
                        Icons.precision_manufacturing_outlined,
                        color: Color(0xff087f70),
                      ),
                    ),
                    title: Text(machine['name'] as String? ?? 'Machine'),
                    subtitle: Text(
                      'ID: $id  •  Serial: ${machine['serial_number'] as String? ?? 'Not supplied'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(machine['status'] as String? ?? 'Unknown'),
                        const SizedBox(width: 12),
                        Icon(
                          selected == id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: const Color(0xff087f70),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            );
          },
        ),
      ],
    );
  }
}
