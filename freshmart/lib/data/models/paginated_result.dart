/// A page of results from a paginated list endpoint.
///
/// Backend envelope: `{ data: [...], meta: { page, limit, total, totalPages } }`
class PaginatedResult<T> {
  final List<T> items;
  final int page;
  final int limit;
  final int total;
  final int totalPages;

  const PaginatedResult({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  });

  bool get hasMore => page < totalPages;

  factory PaginatedResult.fromResponse(
    dynamic data,
    dynamic meta,
    T Function(Map<String, dynamic> json) parse,
  ) {
    int toInt(dynamic v, int fallback) =>
        v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;

    // Support both `data: [...]` and `data: { items: [...] }`.
    final list = data is List
        ? data
        : (data is Map && data['items'] is List ? data['items'] as List : const []);
    final items = list
        .whereType<Map>()
        .map((m) => parse(Map<String, dynamic>.from(m)))
        .toList();

    final m = meta is Map ? meta : (data is Map && data['meta'] is Map ? data['meta'] : const {});
    final limit = toInt(m['limit'], items.length);
    final total = toInt(m['total'], items.length);
    final totalPages = toInt(
        m['totalPages'], limit > 0 ? ((total + limit - 1) ~/ limit) : 1);

    return PaginatedResult(
      items: items,
      page: toInt(m['page'], 1),
      limit: limit,
      total: total,
      totalPages: totalPages,
    );
  }
}

