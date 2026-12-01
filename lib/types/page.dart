typedef FromJson<T> = T Function(Map<String, dynamic> json);

class Page<T> {
  final String? href;
  final List<T> items;
  final int limit;
  final int offset;
  final int total;
  final String? next;
  final String? previous;

  const Page({
    this.href,
    required this.items,
    required this.limit,
    required this.offset,
    required this.total,
    this.next,
    this.previous,
  });

  bool get hasNext => next != null;
  bool get hasPrevious => previous != null;

  /// Offset to request for the next page.
  int get nextOffset => offset + items.length;

  factory Page.fromJson(Map<String, dynamic> json, FromJson<T> fromJson) {
    return Page<T>(
      href: json['href'],
      items: (json['items'] as List<dynamic>? ?? [])
          .where((e) => e != null)
          .map((e) => fromJson(e as Map<String, dynamic>))
          .toList(),
      limit: json['limit'] ?? 0,
      offset: json['offset'] ?? 0,
      total: json['total'] ?? 0,
      next: json['next'],
      previous: json['previous'],
    );
  }

  Map<String, dynamic> toJson(Map<String, dynamic> Function(T item) itemToJson) {
    return {
      "href": href,
      "items": items.map(itemToJson).toList(),
      "limit": limit,
      "offset": offset,
      "total": total,
      "next": next,
      "previous": previous,
    };
  }

  Page<T> copyWith({
    String? href,
    List<T>? items,
    int? limit,
    int? offset,
    int? total,
    String? next,
    String? previous,
  }) {
    return Page<T>(
      href: href ?? this.href,
      items: items ?? this.items,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
      total: total ?? this.total,
      next: next ?? this.next,
      previous: previous ?? this.previous,
    );
  }
}
