import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/providers/core_providers.dart';
import '../../domain/entities/kitchen_daily_row.dart';
import '../../domain/entities/kitchen_stock_in.dart';

// ─── Service ─────────────────────────────────────────────────────────────────

class KitchenApiService {
  KitchenApiService(this._client);

  final Dio _client;

  /// Fetches the full daily sheet (products + logs) for [date] (YYYY-MM-DD).
  Future<List<KitchenDailyRow>> fetchDailySheet(String date) async {
    final response = await _client.get(
      ApiConstants.kitchenDailyEndpoint,
      queryParameters: {'date': date},
    );

    final data = response.data;
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((e) => KitchenDailyRow.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Upserts all rows for [date].
  Future<void> saveDailySheet(String date, List<KitchenDailyRow> rows) async {
    await _client.post(
      ApiConstants.kitchenDailyEndpoint,
      data: {
        'date': date,
        'logs': rows.map((r) => r.toLogPayload()).toList(),
      },
    );
  }

  /// Creates a new ingredient master.
  Future<void> createKitchenProduct({
    required String name,
    required String categoryName,
    required String unit,
    required double minimumStock,
    String? parentId,
  }) async {
    await _client.post(ApiConstants.kitchenProductsEndpoint, data: {
      'name': name.trim(),
      'categoryName': categoryName.trim(),
      'unit': unit.trim(),
      'minimumStock': minimumStock,
      if (parentId != null) 'parentId': parentId,
    });
  }

  /// Uploads Excel/CSV file to bulk import ingredients.
  Future<Map<String, dynamic>> importProductsFromFile(List<int> fileBytes, String fileName) async {
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        fileBytes,
        filename: fileName,
      ),
    });

    final response = await _client.post(
      '${ApiConstants.kitchenProductsEndpoint}/upload',
      data: formData,
    );

    return Map<String, dynamic>.from(response.data);
  }

  /// Updates an existing ingredient master.
  Future<void> updateKitchenProduct({
    required String id,
    String? name,
    String? categoryName,
    String? unit,
    double? minimumStock,
    String? parentId,
  }) async {
    await _client.patch('${ApiConstants.kitchenProductsEndpoint}/$id', data: {
      if (name != null) 'name': name.trim(),
      if (categoryName != null) 'categoryName': categoryName.trim(),
      if (unit != null) 'unit': unit.trim(),
      if (minimumStock != null) 'minimumStock': minimumStock,
      if (parentId != null) 'parentId': parentId,
    });
  }

  /// Deletes (soft-deletes) an ingredient master.
  Future<void> deleteKitchenProduct(String id) async {
    await _client.delete('${ApiConstants.kitchenProductsEndpoint}/$id');
  }

  // ─── Stock-In API ──────────────────────────────────────────────────────────

  /// Fetches stock-in entries for [date].
  Future<List<KitchenStockIn>> fetchStockIns(String date) async {
    final response = await _client.get(
      ApiConstants.kitchenStockInEndpoint,
      queryParameters: {'date': date},
    );
    final data = response.data;
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((e) => KitchenStockIn.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Creates a new stock-in entry.
  Future<KitchenStockIn> createStockIn({
    required String kitchenProductId,
    required String date,
    required String stockInUnit,
    required double quantity,
    required double c2sQuantity,
    required String c2sUnit,
    String? c2sDate,
    double unitPriceRiel = 0,
    double unitPriceDollar = 0,
    double totalPriceRiel = 0,
    double totalPriceDollar = 0,
    String remark = '',
    List<SubDistribution>? subDistributions,
  }) async {
    final response = await _client.post(
      ApiConstants.kitchenStockInEndpoint,
      data: {
        'kitchenProductId': kitchenProductId,
        'date': date,
        'stockInUnit': stockInUnit,
        'quantity': quantity,
        'c2sQuantity': c2sQuantity,
        'c2sUnit': c2sUnit,
        if (c2sDate != null && c2sDate.isNotEmpty) 'c2sDate': c2sDate,
        'unitPriceRiel': unitPriceRiel,
        'unitPriceDollar': unitPriceDollar,
        'totalPriceRiel': totalPriceRiel,
        'totalPriceDollar': totalPriceDollar,
        'remark': remark,
        if (subDistributions != null && subDistributions.isNotEmpty)
          'subDistributions': subDistributions.map((s) => s.toJson()).toList(),
      },
    );
    return KitchenStockIn.fromJson(Map<String, dynamic>.from(response.data));
  }

  /// Deletes a stock-in entry.
  Future<void> deleteStockIn(String id) async {
    await _client.delete('${ApiConstants.kitchenStockInEndpoint}/$id');
  }

  /// Updates an existing stock-in entry (e.g. converting to store stock).
  Future<KitchenStockIn> updateStockIn({
    required String id,
    double? quantity,
    String? stockInUnit,
    double? c2sQuantity,
    String? c2sUnit,
    String? c2sDate,
    double? totalPriceRiel,
    double? totalPriceDollar,
    String? remark,
    List<SubDistribution>? subDistributions,
  }) async {
    final response = await _client.patch(
      '${ApiConstants.kitchenStockInEndpoint}/$id',
      data: {
        if (quantity != null) 'quantity': quantity,
        if (stockInUnit != null) 'stockInUnit': stockInUnit,
        if (c2sQuantity != null) 'c2sQuantity': c2sQuantity,
        if (c2sUnit != null) 'c2sUnit': c2sUnit,
        if (c2sDate != null) 'c2sDate': c2sDate,
        if (totalPriceRiel != null) 'totalPriceRiel': totalPriceRiel,
        if (totalPriceDollar != null) 'totalPriceDollar': totalPriceDollar,
        if (remark != null) 'remark': remark,
        if (subDistributions != null)
          'subDistributions': subDistributions.map((s) => s.toJson()).toList(),
      },
    );
    return KitchenStockIn.fromJson(Map<String, dynamic>.from(response.data));
  }
}

// ─── Providers ────────────────────────────────────────────────────────────────

final kitchenApiServiceProvider = Provider<KitchenApiService>((ref) {
  return KitchenApiService(ref.watch(httpClientInstanceProvider));
});

// ─── Daily Sheet State ────────────────────────────────────────────────────────

class KitchenSheetState {
  const KitchenSheetState({
    this.rows = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.error,
    this.lastSaved,
  });

  final List<KitchenDailyRow> rows;
  final bool isLoading;
  final bool isSaving;
  final String? error;
  final DateTime? lastSaved;

  KitchenSheetState copyWith({
    List<KitchenDailyRow>? rows,
    bool? isLoading,
    bool? isSaving,
    String? error,
    DateTime? lastSaved,
    bool clearError = false,
  }) {
    return KitchenSheetState(
      rows: rows ?? this.rows,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      error: clearError ? null : (error ?? this.error),
      lastSaved: lastSaved ?? this.lastSaved,
    );
  }
}

class KitchenSheetNotifier extends StateNotifier<KitchenSheetState> {
  KitchenSheetNotifier(this._service) : super(const KitchenSheetState());

  final KitchenApiService _service;
  String _currentDate = '';

  String get currentDate => _currentDate;

  Future<void> loadSheet(String date) async {
    _currentDate = date;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final rows = await _service.fetchDailySheet(date);
      state = state.copyWith(rows: rows, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void updateField(String productId, String field, double value) {
    final rows = state.rows.map((row) {
      if (row.kitchenProductId == productId) {
        return KitchenDailyRow(
          no: row.no,
          kitchenProductId: row.kitchenProductId,
          name: row.name,
          categoryName: row.categoryName,
          unit: row.unit,
          minimumStock: row.minimumStock,
          openingStock: field == 'openingStock' ? value : row.openingStock,
          purchased: field == 'purchased' ? value : row.purchased,
          c2s: field == 'c2s' ? value : row.c2s,
          used: field == 'used' ? value : row.used,
          waste: field == 'waste' ? value : row.waste,
          remarks: row.remarks,
          logId: row.logId,
          parentId: row.parentId,
          isSubProduct: row.isSubProduct,
        );
      }
      return row;
    }).toList();
    state = state.copyWith(rows: rows);
  }

  void updateRemarks(String productId, String value) {
    final rows = state.rows.map((row) {
      if (row.kitchenProductId == productId) {
        return KitchenDailyRow(
          no: row.no,
          kitchenProductId: row.kitchenProductId,
          name: row.name,
          categoryName: row.categoryName,
          unit: row.unit,
          minimumStock: row.minimumStock,
          openingStock: row.openingStock,
          purchased: row.purchased,
          used: row.used,
          waste: row.waste,
          remarks: value,
          logId: row.logId,
          parentId: row.parentId,
          isSubProduct: row.isSubProduct,
        );
      }
      return row;
    }).toList();
    state = state.copyWith(rows: rows);
  }

  Future<void> saveSheet() async {
    if (_currentDate.isEmpty) return;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await _service.saveDailySheet(_currentDate, state.rows);
      state = state.copyWith(isSaving: false, lastSaved: DateTime.now());
    } catch (e) {
      state = state.copyWith(isSaving: false, error: e.toString());
    }
  }

  Future<void> addProduct({
    required String name,
    required String categoryName,
    required String unit,
    required double minimumStock,
    String? parentId,
  }) async {
    await _service.createKitchenProduct(
      name: name,
      categoryName: categoryName,
      unit: unit,
      minimumStock: minimumStock,
      parentId: parentId,
    );
    if (_currentDate.isNotEmpty) await loadSheet(_currentDate);
  }

  Future<void> updateProduct({
    required String id,
    required String name,
    required String categoryName,
    required String unit,
    required double minimumStock,
    String? parentId,
  }) async {
    await _service.updateKitchenProduct(
      id: id,
      name: name,
      categoryName: categoryName,
      unit: unit,
      minimumStock: minimumStock,
      parentId: parentId ?? '',
    );
    if (_currentDate.isNotEmpty) await loadSheet(_currentDate);
  }

  Future<void> deleteProduct(String id) async {
    await _service.deleteKitchenProduct(id);
    if (_currentDate.isNotEmpty) await loadSheet(_currentDate);
  }

  Future<Map<String, dynamic>> uploadExcel(List<int> fileBytes, String fileName) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _service.importProductsFromFile(fileBytes, fileName);
      if (_currentDate.isNotEmpty) {
        await loadSheet(_currentDate);
      }
      return result;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      rethrow;
    }
  }
}

final kitchenSheetProvider =
    StateNotifierProvider<KitchenSheetNotifier, KitchenSheetState>((ref) {
  return KitchenSheetNotifier(ref.watch(kitchenApiServiceProvider));
});

// ─── Stock-In State ──────────────────────────────────────────────────────────

class KitchenStockInState {
  const KitchenStockInState({
    this.entries = const [],
    this.isLoading = false,
    this.error,
  });

  final List<KitchenStockIn> entries;
  final bool isLoading;
  final String? error;

  KitchenStockInState copyWith({
    List<KitchenStockIn>? entries,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return KitchenStockInState(
      entries: entries ?? this.entries,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class KitchenStockInNotifier extends StateNotifier<KitchenStockInState> {
  KitchenStockInNotifier(this._service) : super(const KitchenStockInState());

  final KitchenApiService _service;
  String _currentDate = '';

  Future<void> loadStockIns(String date) async {
    _currentDate = date;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final entries = await _service.fetchStockIns(date);
      state = state.copyWith(entries: entries, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> createStockIn({
    required String kitchenProductId,
    required String date,
    required String stockInUnit,
    required double quantity,
    required double c2sQuantity,
    required String c2sUnit,
    String? c2sDate,
    double unitPriceRiel = 0,
    double unitPriceDollar = 0,
    double totalPriceRiel = 0,
    double totalPriceDollar = 0,
    String remark = '',
    List<SubDistribution>? subDistributions,
  }) async {
    await _service.createStockIn(
      kitchenProductId: kitchenProductId,
      date: date,
      stockInUnit: stockInUnit,
      quantity: quantity,
      c2sQuantity: c2sQuantity,
      c2sUnit: c2sUnit,
      c2sDate: c2sDate,
      unitPriceRiel: unitPriceRiel,
      unitPriceDollar: unitPriceDollar,
      totalPriceRiel: totalPriceRiel,
      totalPriceDollar: totalPriceDollar,
      remark: remark,
      subDistributions: subDistributions,
    );
    if (_currentDate.isNotEmpty) await loadStockIns(_currentDate);
  }

  Future<void> deleteStockIn(String id) async {
    await _service.deleteStockIn(id);
    if (_currentDate.isNotEmpty) await loadStockIns(_currentDate);
  }

  Future<void> updateStockIn({
    required String id,
    double? quantity,
    String? stockInUnit,
    double? c2sQuantity,
    String? c2sUnit,
    String? c2sDate,
    double? totalPriceRiel,
    double? totalPriceDollar,
    String? remark,
    List<SubDistribution>? subDistributions,
  }) async {
    await _service.updateStockIn(
      id: id,
      quantity: quantity,
      stockInUnit: stockInUnit,
      c2sQuantity: c2sQuantity,
      c2sUnit: c2sUnit,
      c2sDate: c2sDate,
      totalPriceRiel: totalPriceRiel,
      totalPriceDollar: totalPriceDollar,
      remark: remark,
      subDistributions: subDistributions,
    );
    if (_currentDate.isNotEmpty) await loadStockIns(_currentDate);
  }
}

final kitchenStockInProvider =
    StateNotifierProvider<KitchenStockInNotifier, KitchenStockInState>((ref) {
  return KitchenStockInNotifier(ref.watch(kitchenApiServiceProvider));
});
