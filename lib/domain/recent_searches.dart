/// Maximum recent searches kept.
const recentSearchLimit = 8;

/// [recent] with [query] added at the front: trimmed, blank ignored, an
/// earlier case-insensitive duplicate removed, capped at [recentSearchLimit].
List<String> addRecentSearch(List<String> recent, String query) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return recent;
  final lower = trimmed.toLowerCase();
  return [
    trimmed,
    ...recent.where((r) => r.toLowerCase() != lower),
  ].take(recentSearchLimit).toList();
}
