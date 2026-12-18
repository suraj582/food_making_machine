part of 'content_screens.dart';

class FoodScreen extends ConsumerStatefulWidget {
  const FoodScreen({super.key});
  @override
  ConsumerState<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends ConsumerState<FoodScreen> {
  String _query = '';
  String _category = 'All';

  @override
  Widget build(BuildContext context) {
    final foods = ref.watch(foodsProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Food menu',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(foodsProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Approved foods and recipes are supplied by the backend catalogue.',
        ),
        const SizedBox(height: 20),
        TextField(
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: const InputDecoration(
            labelText: 'Search food',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 12),
        foods.when(
          loading: () =>
              const _Panel(child: Center(child: CircularProgressIndicator())),
          error: (error, _) => _Panel(
            child: _MessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Catalogue unavailable',
              detail: error.toString(),
              action: TextButton(
                onPressed: () => ref.invalidate(foodsProvider),
                child: const Text('Retry'),
              ),
            ),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const _Panel(
                child: _MessageState(
                  icon: Icons.restaurant_menu_outlined,
                  title: 'No approved foods yet',
                  detail: 'Add confirmed food items and recipes to the backend before offering machine preparation.',
                ),
              );
            }
            final categories = [
              'All',
              ...items
                  .map((item) => item['category'] as String? ?? '')
                  .where((value) => value.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort(),
            ];
            if (!categories.contains(_category)) _category = 'All';
            final filtered = items.where((item) {
              final matchesText =
                  (item['name'] as String? ?? '').toLowerCase().contains(
                    _query,
                  ) ||
                  (item['description'] as String? ?? '').toLowerCase().contains(
                    _query,
                  );
              final matchesCategory =
                  _category == 'All' || item['category'] == _category;
              return matchesText && matchesCategory;
            }).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _category = value ?? 'All'),
                  ),
                ),
                const SizedBox(height: 14),
                if (filtered.isEmpty)
                  const _Panel(
                    child: _MessageState(
                      icon: Icons.search_off,
                      title: 'No matching food',
                      detail: 'Try another name or category.',
                    ),
                  )
                else
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: filtered
                        .map(
                          (item) => SizedBox(
                            width: 280,
                            child: _FoodCard(item: item),
                          ),
                        )
                        .toList(),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FoodCard extends ConsumerWidget {
  const _FoodCard({required this.item});
  final Map<String, dynamic> item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(selectedMachineProvider);
    final available = item['available'] as bool? ?? false;
    final recipes = (item['recipes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final recipe = _recipeForMachine(recipes, machine);
    final imageUrl = item['image_url'] as String?;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Preparation summary'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _KeyValue(
                  label: 'Food',
                  value: item['name'] as String? ?? 'Food item',
                ),
                _KeyValue(
                  label: 'Machine',
                  value: machine ?? 'No machine selected',
                ),
                _KeyValue(
                  label: 'Catalog status',
                  value: available ? 'Available in catalog' : 'Unavailable',
                ),
                _KeyValue(
                  label: 'Approved recipe',
                  value:
                      recipe?['recipe_id'] as String? ??
                      'None for the selected machine',
                ),
                _KeyValue(
                  label: 'Estimated preparation time',
                  value: _formatPreparationTime(
                    recipe?['estimated_preparation_seconds'],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Hardware protocol and safety configuration are not set up. Machine preparation is disabled until the approved machine specification is added.',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
              const ElevatedButton(
                onPressed: null,
                child: Text('Start unavailable'),
              ),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _foodImage(imageUrl),
              const SizedBox(height: 14),
              Text(
                item['name'] as String? ?? 'Food item',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                item['description'] as String? ?? 'No description provided.',
              ),
              const SizedBox(height: 12),
              Text(item['category'] as String? ?? 'Uncategorized'),
              const SizedBox(height: 12),
              Chip(
                label: Text(
                  available ? 'Available in catalog' : 'Not available',
                ),
              ),
              Text(
                'Tap to review. Hardware protocol is not configured; machine preparation is disabled.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, dynamic>? _recipeForMachine(
    List<Map<String, dynamic>> recipes,
    String? machine,
  ) {
    if (machine != null) {
      for (final recipe in recipes) {
        if (recipe['machine_id'] == machine) return recipe;
      }
    }
    for (final recipe in recipes) {
      if (recipe['machine_id'] == null) return recipe;
    }
    return null;
  }

  Widget _foodImage(String? imageUrl) {
    const assetPrefix = 'asset:';
    if (imageUrl != null && imageUrl.startsWith(assetPrefix)) {
      return Image.asset(
        imageUrl.substring(assetPrefix.length),
        height: 150,
        width: double.infinity,
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return const _FoodImagePlaceholder();
        },
        errorBuilder: (_, _, _) => const _FoodImagePlaceholder(),
      );
    }
    final uri = imageUrl == null ? null : Uri.tryParse(imageUrl);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return const _FoodImagePlaceholder();
    }
    return Image.network(
      uri.toString(),
      height: 150,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const _FoodImagePlaceholder(),
    );
  }

  String _formatPreparationTime(Object? seconds) {
    if (seconds is! num || seconds <= 0) return 'Not provided';
    final totalSeconds = seconds.toInt();
    final minutes = totalSeconds ~/ 60;
    final remainder = totalSeconds % 60;
    if (minutes == 0) return '$remainder sec';
    if (remainder == 0) return '$minutes min';
    return '$minutes min $remainder sec';
  }
}

class _FoodImagePlaceholder extends StatelessWidget {
  const _FoodImagePlaceholder();
  @override
  Widget build(BuildContext context) => Container(
    height: 150,
    width: double.infinity,
    color: const Color(0xffe4f3ef),
    alignment: Alignment.center,
    child: const Icon(
      Icons.restaurant_outlined,
      size: 42,
      color: Color(0xff087f70),
    ),
  );
}
