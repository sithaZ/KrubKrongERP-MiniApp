import 'package:equatable/equatable.dart';

/// Master record for a kitchen ingredient / raw material.
class KitchenProduct extends Equatable {
  const KitchenProduct({
    required this.id,
    required this.name,
    required this.categoryName,
    required this.unit,
    required this.minimumStock,
  });

  final String id;
  final String name;
  final String categoryName;
  final String unit;
  final double minimumStock;

  factory KitchenProduct.fromJson(Map<String, dynamic> json) {
    return KitchenProduct(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      categoryName: json['categoryName']?.toString() ?? '',
      unit: json['unit']?.toString() ?? '',
      minimumStock: (json['minimumStock'] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  List<Object?> get props => [id, name, categoryName, unit, minimumStock];
}

/// A single row of the daily kitchen log sheet.
/// All numeric fields are mutable so the DataTable cells can update them live.
class KitchenDailyRow {
  KitchenDailyRow({
    required this.no,
    required this.kitchenProductId,
    required this.name,
    required this.categoryName,
    required this.unit,
    required this.minimumStock,
    required this.openingStock,
    required this.purchased,
    this.c2s = 0.0,
    required this.used,
    required this.waste,
    required this.remarks,
    this.logId,
    this.parentId,
    this.isSubProduct = false,
  });

  final String? no;
  final String kitchenProductId;
  final String name;
  final String categoryName;
  final String unit;
  final double minimumStock;
  final String? parentId;
  final bool isSubProduct;

  // Editable daily fields
  double openingStock;
  double purchased;
  double c2s;
  double used;
  double waste;
  String remarks;
  String? logId;

  // Derived (computed from mutable fields)
  double get availableStock => openingStock + purchased + c2s;
  double get closingStock {
    final result = availableStock - used - waste;
    return result < 0 ? 0 : result;
  }

  factory KitchenDailyRow.fromJson(Map<String, dynamic> json) {
    return KitchenDailyRow(
      no: json['no']?.toString(),
      kitchenProductId: json['kitchenProductId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      categoryName: json['categoryName']?.toString() ?? '',
      unit: json['unit']?.toString() ?? '',
      minimumStock: (json['minimumStock'] as num?)?.toDouble() ?? 0.0,
      openingStock: (json['openingStock'] as num?)?.toDouble() ?? 0.0,
      purchased: (json['purchased'] as num?)?.toDouble() ?? 0.0,
      c2s: (json['c2s'] as num?)?.toDouble() ?? 0.0,
      used: (json['used'] as num?)?.toDouble() ?? 0.0,
      waste: (json['waste'] as num?)?.toDouble() ?? 0.0,
      remarks: json['remarks']?.toString() ?? '',
      logId: json['logId']?.toString(),
      parentId: json['parentId']?.toString(),
      isSubProduct: json['isSubProduct'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toLogPayload() => {
        'kitchenProductId': kitchenProductId,
        'openingStock': openingStock,
        'purchased': purchased,
        'c2s': c2s,
        'used': used,
        'waste': waste,
        'remarks': remarks,
      };
}
