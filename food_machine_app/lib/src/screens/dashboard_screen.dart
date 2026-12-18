part of 'content_screens.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machines = ref.watch(machinesProvider);
    final health = ref.watch(healthProvider);
    final active = ref.watch(activePreparationProvider);
    final selectedId = ref.watch(selectedMachineProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Machine overview',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () {
                ref.invalidate(healthProvider);
                ref.invalidate(machinesProvider);
                ref.invalidate(activePreparationProvider);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Connection checks refresh every 10 seconds. Machine values appear only when supplied by a verified source.',
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            _StatusCard(
              title: 'Backend',
              icon: Icons.cloud_outlined,
              asyncValue: health.when(
                data: (v) => formatStatus(v['backend']),
                error: (_, _) => 'Unavailable',
                loading: () => 'Checking…',
              ),
            ),
            _StatusCard(
              title: 'Database',
              icon: Icons.storage_outlined,
              asyncValue: health.when(
                data: (v) => formatStatus(v['database']),
                error: (_, _) => 'Unknown',
                loading: () => 'Checking…',
              ),
            ),
            _StatusCard(
              title: 'Broker',
              icon: Icons.hub_outlined,
              asyncValue: health.when(
                data: (v) => formatStatus(v['mqtt']),
                error: (_, _) => 'Unknown',
                loading: () => 'Checking…',
              ),
            ),
            _StatusCard(
              title: 'Machine',
              icon: Icons.precision_manufacturing_outlined,
              asyncValue: machines.when(
                data: (v) => v.isEmpty
                    ? 'Not configured'
                    : formatStatus(
                        v.firstWhere(
                          (item) => item['machine_id'] == selectedId,
                          orElse: () => v.first,
                        )['status'],
                      ),
                error: (_, _) => 'Unknown',
                loading: () => 'Checking…',
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        machines.when(
          loading: () =>
              const _Panel(child: Center(child: CircularProgressIndicator())),
          error: (error, _) => _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Machine status is unavailable',
              detail: error.toString(),
              action: TextButton.icon(
                onPressed: () => ref.invalidate(machinesProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ),
          ),
          data: (items) => items.isEmpty
              ? const _Panel(
                  child: _MessageState(
                    icon: Icons.precision_manufacturing_outlined,
                    title: 'No machine is configured',
                    detail: 'Add machine identity and approved connection settings in the backend to see verified status here.',
                  ),
                )
              : _machineSummary(
                  context,
                  items.firstWhere(
                    (item) => item['machine_id'] == selectedId,
                    orElse: () => items.first,
                  ),
                ),
        ),
        const SizedBox(height: 20),
        Text(
          'Current preparation',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        active.when(
          loading: () =>
              const _Panel(child: Center(child: CircularProgressIndicator())),
          error: (error, _) => _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Preparation record unavailable',
              detail: error.toString(),
              action: TextButton(
                onPressed: () => ref.invalidate(activePreparationProvider),
                child: const Text('Retry'),
              ),
            ),
          ),
          data: (session) => session == null
              ? const _Panel(
                  child: _MessageState(
                    icon: Icons.hourglass_empty,
                    title: 'No active preparation',
                    detail: 'A session appears when the backend has a persisted active preparation record.',
                  ),
                )
              : _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session['food_name'] as String? ?? 'Preparation',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      _KeyValue(
                        label: 'Machine',
                        value:
                            session['machine_id'] as String? ?? 'Not supplied',
                      ),
                      _KeyValue(
                        label: 'Recorded status',
                        value: session['status'] as String? ?? 'Unknown',
                      ),
                      _KeyValue(
                        label: 'Started',
                        value:
                            session['started_at'] as String? ?? 'Not supplied',
                      ),
                      const _MessageState(
                        icon: Icons.info_outline,
                        title: 'Live progress not verified',
                        detail: 'This is a persisted backend record. Progress and sensor readings require the approved machine protocol.',
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _machineSummary(BuildContext context, Map<String, dynamic> machine) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            machine['name'] as String? ?? 'Machine',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text('ID: ${machine['machine_id'] as String? ?? 'Not supplied'}'),
          const SizedBox(height: 16),
          const Divider(),
          _KeyValue(
            label: 'Operating state',
            value: formatStatus(machine['status']),
          ),
          _KeyValue(
            label: 'Serial number',
            value: machine['serial_number'] as String? ?? 'Not supplied',
          ),
          const SizedBox(height: 12),
          const _MessageState(
            icon: Icons.lock_outline,
            title: 'Control is disabled',
            detail: 'The vendor protocol and safety approval are pending. No machine commands can be sent.',
          ),
        ],
      );
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.title,
    required this.icon,
    required this.asyncValue,
  });
  final String title;
  final IconData icon;
  final String asyncValue;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 210,
    child: _Panel(
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xffe4f3ef),
            child: Icon(icon, color: const Color(0xff087f70)),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                asyncValue,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
