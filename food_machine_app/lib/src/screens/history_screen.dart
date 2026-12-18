part of 'content_screens.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});
  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  final List<Map<String, dynamic>> _items = [];
  Timer? _searchDebounce;
  bool _loading = true;
  bool _hasMore = false;
  String? _error;
  String _status = 'All';
  int _offset = 0;
  int _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    if (_loading && !reset) return;
    final generation = ++_requestGeneration;
    final offset = reset ? 0 : _offset;
    final query = _search.text.trim();
    final status = _status;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _offset = 0;
        _hasMore = false;
      }
    });
    try {
      final session = ref.read(authControllerProvider).value;
      if (session == null) throw const ApiException('Sign in to view history.');
      final parameters = <String, String>{
        'limit': '50',
        'offset': '$offset',
        if (query.isNotEmpty) 'q': query,
        if (status != 'All') 'status': status,
      };
      final result = await ref
          .read(apiClientProvider)
          .get(
            '/preparations?${Uri(queryParameters: parameters).query}',
            token: session.token,
          );
      final page = (result['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (!mounted || generation != _requestGeneration) return;
      if (ref.read(authControllerProvider).value?.token != session.token) {
        setState(() {
          _items.clear();
          _offset = 0;
          _hasMore = false;
          _loading = false;
        });
        return;
      }
      setState(() {
        _items.addAll(page);
        _offset += page.length;
        _hasMore = result['has_more'] as bool? ?? false;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _scheduleSearch() {
    _searchDebounce?.cancel();
    ++_requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _load(reset: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Preparation history',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text('Search and filter persisted preparation records.'),
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 320,
              child: TextField(
                controller: _search,
                onChanged: (_) => _scheduleSearch(),
                decoration: const InputDecoration(
                  labelText: 'Search history',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Final status'),
                items:
                    const [
                          'All',
                          'completed',
                          'acknowledged',
                          'failed',
                          'cancelled',
                          'rejected',
                          'timed_out',
                          'preparing',
                          'pending',
                          'unknown',
                        ]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(
                              value == 'All'
                                  ? value
                                  : value.replaceAll('_', ' '),
                            ),
                          ),
                        )
                        .toList(),
                onChanged: (value) {
                  setState(() => _status = value ?? 'All');
                  _load(reset: true);
                },
              ),
            ),
            OutlinedButton.icon(
              onPressed: _loading ? null : () => _load(reset: true),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_error != null)
          _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'History unavailable',
              detail: _error!,
              action: TextButton(
                onPressed: () => _load(reset: true),
                child: const Text('Retry'),
              ),
            ),
          )
        else if (_loading && _items.isEmpty)
          const _Panel(child: Center(child: CircularProgressIndicator()))
        else if (_items.isEmpty && !_loading)
          _Panel(
            child: _MessageState(
              icon: Icons.history,
              title: _search.text.trim().isNotEmpty || _status != 'All'
                  ? 'No matching records'
                  : 'No history yet',
              detail: _search.text.trim().isNotEmpty || _status != 'All'
                  ? 'Try a different search or status filter.'
                  : 'Preparation records will appear after an authoritative machine event is persisted.',
            ),
          )
        else
          _HistoryTable(items: _items),
        if (_loading && _items.isNotEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (!_loading && _hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.center,
              child: OutlinedButton(
                onPressed: () => _load(),
                child: const Text('Load more'),
              ),
            ),
          ),
      ],
    );
  }
}

class _HistoryTable extends StatelessWidget {
  const _HistoryTable({required this.items});
  final List<Map<String, dynamic>> items;
  @override
  Widget build(BuildContext context) => _Panel(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Preparation')),
          DataColumn(label: Text('Food')),
          DataColumn(label: Text('Started')),
          DataColumn(label: Text('Completed')),
          DataColumn(label: Text('Duration')),
          DataColumn(label: Text('Status')),
          DataColumn(label: Text('Machine')),
        ],
        rows: items
            .map(
              (item) => DataRow(
                cells: [
                  DataCell(Text(item['id'] as String? ?? '—')),
                  DataCell(Text(item['food_name'] as String? ?? '—')),
                  DataCell(Text(_date(item['started_at']))),
                  DataCell(Text(_date(item['completed_at']))),
                  DataCell(Text(_duration(item['duration_seconds']))),
                  DataCell(Text(item['status'] as String? ?? 'Unknown')),
                  DataCell(Text(item['machine_id'] as String? ?? '—')),
                ],
              ),
            )
            .toList(),
      ),
    ),
  );
  String _date(Object? value) {
    if (value is! String) return '—';
    final parsed = DateTime.tryParse(value);
    return parsed == null
        ? '—'
        : DateFormat.yMMMd().add_jm().format(parsed.toLocal());
  }

  String _duration(Object? value) {
    final seconds = int.tryParse(value?.toString() ?? '');
    if (seconds == null || seconds < 0) return '—';
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final remainingSeconds = duration.inSeconds.remainder(60);
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m ${remainingSeconds}s';
    return '${remainingSeconds}s';
  }
}
