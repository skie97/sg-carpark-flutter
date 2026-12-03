import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/carpark_detail/carpark_detail_screen.dart';
import '../features/find_map/find_map_screen.dart';
import '../features/home_shell.dart';
import '../features/saved/saved_screen.dart';
import '../features/search/search_screen.dart';

/// Every route path, in one place.
abstract final class Routes {
  static const find = '/find';

  /// The Find map centred on one carpark, listing its neighbours.
  static String findCarpark(String number) =>
      Uri(path: find, queryParameters: {'carpark': number}).toString();
  static const saved = '/saved';
  static const search = '/search';
  static String carpark(String number) =>
      '/carpark/${Uri.encodeComponent(number)}';
}

/// Where the app opens; overridable so tests can start on any screen.
final initialLocationProvider = Provider<String>((_) => Routes.find);

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: ref.read(initialLocationProvider),
    routes: [
      // Find and Saved are tabs; Search and Detail cover the bottom bar.
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.find,
                builder: (_, state) =>
                    FindMapScreen(focus: state.uri.queryParameters['carpark']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.saved,
                builder: (_, _) => const SavedScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: Routes.search, builder: (_, _) => const SearchScreen()),
      GoRoute(
        path: '/carpark/:number',
        builder: (_, state) =>
            CarparkDetailScreen(number: state.pathParameters['number']!),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
