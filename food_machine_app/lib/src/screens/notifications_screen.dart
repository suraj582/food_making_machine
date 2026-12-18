part of 'content_screens.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(eventsProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Events and notifications',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(eventsProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('Machine events are shown when supplied by the backend.'),
        const SizedBox(height: 20),
        events.when(
          loading: () =>
              const _Panel(child: Center(child: CircularProgressIndicator())),
          error: (error, _) => _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Events unavailable',
              detail: error.toString(),
              action: TextButton(
                onPressed: () => ref.invalidate(eventsProvider),
                child: const Text('Retry'),
              ),
            ),
          ),
          data: (items) => items.isEmpty
              ? const _Panel(
                  child: _MessageState(
                    icon: Icons.notifications_none,
                    title: 'No events available',
                    detail: 'No machine events have been received. Connection and fault events will appear here when configured.',
                  ),
                )
              : _Panel(
                  child: Column(
                    children: items
                        .map(
                          (item) => ListTile(
                            leading: Icon(
                              item['type'] == 'machine_fault'
                                  ? Icons.warning_amber_rounded
                                  : Icons.notifications_outlined,
                              color: item['type'] == 'machine_fault'
                                  ? const Color(0xffb54708)
                                  : const Color(0xff087f70),
                            ),
                            title: Text(
                              item['title'] as String? ?? 'System event',
                            ),
                            subtitle: Text(item['message'] as String? ?? ''),
                            trailing: Text(item['timestamp'] as String? ?? ''),
                          ),
                        )
                        .toList(),
                  ),
                ),
        ),
      ],
    );
  }
}
