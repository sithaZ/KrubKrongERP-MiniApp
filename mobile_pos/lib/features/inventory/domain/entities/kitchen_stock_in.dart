import 'package:equatable/equatable.dart';

/// Represents how a purchase distributes to a sub-ingredient.
class SubDistribution extends Equatable {
  const SubDistribution({
    required this.kitchenProductId,
    required this.name,
    required this.quantity,
    required this.unit,
  });

  final String kitchenProductId;
  final String name;
  final double quantity;
  final String unit;

  factory SubDistribution.fromJson(Map<String, dynamic> json) {
    return SubDistribution(
      kitchenProductId: json['kitchenProductId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0.0,
      unit: json['unit']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'kitchenProductId': kitchenProductId,
        'name': name,
        'quantity': quantity,
        'unit': unit,
      };

  @override
  List<Object?> get props => [kitchenProductId, name, quantity, unit];
}

/// A single stock-in (purchase) entry for a kitchen ingredient.
class KitchenStockIn extends Equatable {
  const KitchenStockIn({
    required this.id,
    required this.kitchenProductId,
    required this.date,
    required this.categoryName,
    required this.productName,
    required this.stockInUnit,
    required this.quantity,
    required this.unitPriceRiel,
    required this.unitPriceDollar,
    required this.totalPriceRiel,
    required this.totalPriceDollar,
    required this.remark,
    required this.c2sQuantity,
    required this.c2sUnit,
    this.c2sDate = '',
    this.subDistributions = const [],
    this.createdAt,
  });

  final String id;
  final String kitchenProductId;
  final String date;
  final String categoryName;
  final String productName;
  final String stockInUnit;
  final double quantity;
  final double unitPriceRiel;
  final double unitPriceDollar;
  final double totalPriceRiel;
  final double totalPriceDollar;
  final String remark;
  final double c2sQuantity;
  final String c2sUnit;
  final String c2sDate;
  final List<SubDistribution> subDistributions;
  final DateTime? createdAt;

  factory KitchenStockIn.fromJson(Map<String, dynamic> json) {
    final dateStr = json['date']?.toString() ?? '';
    return KitchenStockIn(
      id: json['id']?.toString() ?? '',
      kitchenProductId: json['kitchenProductId']?.toString() ?? '',
      date: dateStr,
      categoryName: json['categoryName']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      stockInUnit: json['stockInUnit']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0.0,
      unitPriceRiel: (json['unitPriceRiel'] as num?)?.toDouble() ?? 0.0,
      unitPriceDollar: (json['unitPriceDollar'] as num?)?.toDouble() ?? 0.0,
      totalPriceRiel: (json['totalPriceRiel'] as num?)?.toDouble() ?? 0.0,
      totalPriceDollar: (json['totalPriceDollar'] as num?)?.toDouble() ?? 0.0,
      remark: json['remark']?.toString() ?? '',
      c2sQuantity: (json['c2sQuantity'] as num?)?.toDouble() ?? 0.0,
      c2sUnit: json['c2sUnit']?.toString() ?? '',
      c2sDate: json['c2sDate']?.toString() ?? dateStr,
      subDistributions: (json['subDistributions'] as List<dynamic>?)
              ?.map((e) => SubDistribution.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  @override
  List<Object?> get props => [id, kitchenProductId, date, c2sDate, quantity];
}
