import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router.dart';
import '../../data/carpark_lookup.dart';
import '../../data/recent_searches_store.dart';
import '../../data/user_location.dart';
import '../../domain/carpark.dart';
import '../../domain/carpark_search.dart';
import '../common/carpark_row.dart';
import '../common/live_widgets.dart';

/// Search by carpark number (prefix), street or mall name (substring), with
/// live lots.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @visibleForTesting
  static Key resultKey(String id) => ValueKey('search-result-$id');

  /// Long result lists are cut here; a more specific query narrows them.
  static const maximumResults = 100;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _query = TextEditingController();
  var _mode = SearchMode.all;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(Carpark carpark) {
    ref.read(recentSearchesProvider.notifier).add(_query.text);
    context.push(Routes.carpark(carpark.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _query,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (q) => ref.read(recentSearchesProvider.notifier).add(q),
          decoration: const InputDecoration(
            hintText: 'Carpark no., street or mall',
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_query.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: _query.clear,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<SearchMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: SearchMode.all, label: Text('All')),
                  ButtonSegment(value: SearchMode.street, label: Text('Street')),
                  ButtonSegment(
                    value: SearchMode.carparkNumber,
                    label: Text('Carpark no.'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) =>
                    setState(() => _mode = selection.single),
              ),
            ),
          ),
          const LiveFeedStatusBanner(),
          Expanded(
            child: _query.text.trim().isEmpty
                ? _RecentSearches(onPick: (q) => _query.text = q)
                : _Results(query: _query.text, mode: _mode, onOpen: _open),
          ),
        ],
      ),
    );
  }
}

class _RecentSearches extends ConsumerWidget {
  const _RecentSearches({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentSearchesProvider).value ?? const [];
    if (recent.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Try a carpark number like BE12, a street like Bedok North, '
          'or a mall like Suntec City.',
        ),
      );
    }
    return ListView(
      children: [
        ListTile(
          title: Text('Recent', style: Theme.of(context).textTheme.titleSmall),
          trailing: TextButton(
            onPressed: () => ref.read(recentSearchesProvider.notifier).clear(),
            child: const Text('Clear'),
          ),
        ),
        for (final query in recent)
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(query),
            onTap: () => onPick(query),
          ),
      ],
    );
  }
}

class _Results extends ConsumerWidget {
  const _Results({required this.query, required this.mode, required this.onOpen});

  final String query;
  final SearchMode mode;
  final ValueChanged<Carpark> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directory = ref.watch(carparksProvider);
    final carparks = directory.value;
    if (carparks == null) {
      return Center(
        child: directory.hasError
            ? const Text('Couldn’t load the carpark list')
            : const CircularProgressIndicator(),
      );
    }
    final location = ref.watch(userLocationProvider).value?.pointIfKnown;
    final results = searchCarparks(carparks.values, query, mode, near: location);
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text('No carparks match “${query.trim()}”'),
      );
    }
    return ListView.builder(
      itemCount: results.length.clamp(0, SearchScreen.maximumResults),
      itemBuilder: (_, index) => CarparkRow(
        key: SearchScreen.resultKey(results[index].id),
        carpark: results[index],
        from: location,
        onTap: () => onOpen(results[index]),
      ),
    );
  }
}
