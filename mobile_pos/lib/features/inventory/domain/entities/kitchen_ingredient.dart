import 'package:equatable/equatable.dart';

class KitchenIngredient extends Equatable {
  const KitchenIngredient({
    required this.id,
    required this.name,
    required this.category,
    required this.stockQuantity,
    required this.uom,
  });

  final String id;
  final String name;
  final String category;
  final double stockQuantity;
  final String uom;

  KitchenIngredient copyWith({
    String? id,
    String? name,
    String? category,
    double? stockQuantity,
    String? uom,
  }) {
    return KitchenIngredient(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      uom: uom ?? this.uom,
    );
  }

  @override
  List<Object?> get props => [id, name, category, stockQuantity, uom];
}
