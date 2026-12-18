part of 'content_screens.dart';

class ActivePreparationScreen extends ConsumerWidget {
  const ActivePreparationScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activePreparationProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Live preparation',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(activePreparationProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Session status is authoritative only when reported by the verified machine interface.',
        ),
        const SizedBox(height: 20),
        active.when(
          loading: () =>
              const _Panel(child: Center(child: CircularProgressIndicator())),
          error: (error, _) => _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Preparation status unavailable',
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
                    detail: 'A preparation appears here only after a supported machine workflow has been approved and its state is persisted by the backend.',
                  ),
                )
              : _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session['food_name'] as String? ?? 'Preparation',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),
                      _KeyValue(
                        label: 'Session ID',
                        value: session['id'] as String? ?? 'Not supplied',
                      ),
                      _KeyValue(
                        label: 'Machine ID',
                        value:
                            session['machine_id'] as String? ?? 'Not supplied',
                      ),
                      _KeyValue(
                        label: 'Status',
                        value: session['status'] as String? ?? 'Unknown',
                      ),
                      _KeyValue(
                        label: 'Started',
                        value:
                            session['started_at'] as String? ?? 'Not supplied',
                      ),
                      const SizedBox(height: 16),
                      const _MessageState(
                        icon: Icons.info_outline,
                        title: 'Progress and readings not supplied',
                        detail: 'The current protocol does not confirm progress, elapsed-time, temperature or sensor fields.',
                      ),
                      const SizedBox(height: 12),
                      const _MessageState(
                        icon: Icons.lock_outline,
                        title: 'Machine controls are disabled',
                        detail: 'No pause, resume, stop or reset command will be sent until supported operations and safety behavior are approved.',
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
