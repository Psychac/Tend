import 'core.dart';

/// A group of items, such as "Home" or "Health" (4.1). Presentational and
/// last-write-wins; it never changes a result.
class Category {
  const Category({
    required this.id,
    required this.name,
    this.color,
    this.sortOrder = 0,
    required this.createdBy,
  });

  final String id;
  final String name;
  final String? color;
  final int sortOrder;
  final String createdBy;

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'color': color,
    'sort_order': sortOrder,
    'created_by': createdBy,
  };

  factory Category.fromRow(Map<String, Object?> row) => Category(
    id: field<String>(row, 'id'),
    name: field<String>(row, 'name'),
    color: row['color'] as String?,
    sortOrder: row['sort_order'] as int? ?? 0,
    createdBy: field<String>(row, 'created_by'),
  );
}

/// A free-form label on items (4.1).
class Tag {
  const Tag({required this.id, required this.name, required this.createdBy});

  final String id;
  final String name;
  final String createdBy;

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'created_by': createdBy,
  };

  factory Tag.fromRow(Map<String, Object?> row) => Tag(
    id: field<String>(row, 'id'),
    name: field<String>(row, 'name'),
    createdBy: field<String>(row, 'created_by'),
  );
}
