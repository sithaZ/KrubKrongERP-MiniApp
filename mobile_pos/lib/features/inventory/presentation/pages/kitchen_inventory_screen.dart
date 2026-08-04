import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../core/core.dart';
import '../../../../core/utils/file_saver.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/kitchen_inventory_provider.dart';
import '../../domain/entities/kitchen_daily_row.dart';
import 'kitchen_stock_in_tab.dart';

class KitchenInventoryScreen extends ConsumerStatefulWidget {
  const KitchenInventoryScreen({super.key});

  @override
  ConsumerState<KitchenInventoryScreen> createState() =>
      _KitchenInventoryScreenState();
}

class _KitchenInventoryScreenState
    extends ConsumerState<KitchenInventoryScreen>
    with SingleTickerProviderStateMixin {
  late DateTime _selectedDate;
  String _selectedCategory = 'All';
  late final TextEditingController _searchCtrl;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _searchCtrl = TextEditingController();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(kitchenSheetProvider.notifier)
          .loadSheet(_formatDate(_selectedDate));
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _displayDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _selectedCategory = 'All';
      });
      ref.read(kitchenSheetProvider.notifier).loadSheet(_formatDate(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheetState = ref.watch(kitchenSheetProvider);
    final user = ref.watch(currentUserProvider);
    final canManage = user?.isManager == true || user?.isOwnerOrAdmin == true;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    final categories = [
      'All',
      ...sheetState.rows.map((r) => r.categoryName).toSet().toList()..sort()
    ];
    if (!categories.contains(_selectedCategory)) {
      _selectedCategory = 'All';
    }
    final searchQuery = _searchCtrl.text.trim().toLowerCase();
    
    // Step 1: Filter by category first
    final catFiltered = _selectedCategory == 'All'
        ? sheetState.rows
        : sheetState.rows
            .where((r) => r.categoryName == _selectedCategory)
            .toList();

    // Step 2: Apply search query with hierarchical awareness
    List<KitchenDailyRow> filteredRows;
    if (searchQuery.isEmpty) {
      filteredRows = catFiltered;
    } else {
      // Find IDs of rows that directly match the query
      final directMatchIds = catFiltered
          .where((r) =>
              r.name.toLowerCase().contains(searchQuery) ||
              r.categoryName.toLowerCase().contains(searchQuery))
          .map((r) => r.kitchenProductId)
          .toSet();

      filteredRows = catFiltered.where((r) {
        if (directMatchIds.contains(r.kitchenProductId)) return true;

        // If this is a child, is its parent a direct match?
        if (r.isSubProduct &&
            r.parentId != null &&
            directMatchIds.contains(r.parentId)) {
          return true;
        }

        // If this is a parent, does it have any child that is a direct match?
        final hasMatchingChild = catFiltered.any((c) =>
            c.isSubProduct &&
            c.parentId == r.kitchenProductId &&
            directMatchIds.contains(c.kitchenProductId));
        if (hasMatchingChild) return true;

        return false;
      }).toList();
    }

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBg : AppTheme.lightBg,
      appBar: AppBar(
        title: const Text('Kitchen Raw'),
        actions: [
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(_displayDate(_selectedDate)),
            style: TextButton.styleFrom(
              foregroundColor: isDark ? Colors.white70 : AppTheme.primary,
            ),
          ),
          IconButton(
            onPressed: filteredRows.isEmpty
                ? null
                : () => _showExportImageDialog(context, filteredRows, _displayDate(_selectedDate)),
            icon: const Icon(Icons.image_outlined),
            tooltip: 'Export Table as Image',
          ),
          const SizedBox(width: 4),
          if (canManage)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: sheetState.isSaving
                    ? null
                    : () => ref.read(kitchenSheetProvider.notifier).saveSheet(),
                icon: sheetState.isSaving
                    ? const SizedBox(width: 14, height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded, size: 16),
                label: Text(sheetState.isSaving ? 'Saving…' : 'Save'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.success,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.primary,
          labelColor: isDark ? Colors.white : AppTheme.primary,
          unselectedLabelColor: isDark ? Colors.white38 : Colors.black45,
          tabs: const [
            Tab(icon: Icon(Icons.grid_on_rounded, size: 18), text: 'Stock Tracking'),
            Tab(icon: Icon(Icons.add_shopping_cart_rounded, size: 18), text: 'Stock In'),
          ],
        ),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _showAddProductSheet(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Ingredient'),
              backgroundColor: AppTheme.info,
            )
          : null,
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Stock Tracking
          _buildStockTrackingTab(sheetState, canManage, isDark, theme, categories, filteredRows),
          // Tab 2: Stock In
          KitchenStockInTab(date: _formatDate(_selectedDate), canManage: canManage),
        ],
      ),
    );
  }

  Widget _buildStockTrackingTab(
    KitchenSheetState sheetState,
    bool canManage,
    bool isDark,
    ThemeData theme,
    List<String> categories,
    List<KitchenDailyRow> filteredRows,
  ) {
    return Column(
      children: [
        if (sheetState.lastSaved != null)
          Container(
            color: AppTheme.successSurface,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, size: 14, color: AppTheme.success),
                const SizedBox(width: 6),
                Text('Saved successfully',
                    style: theme.textTheme.labelSmall?.copyWith(color: AppTheme.success)),
              ],
            ),
          ),
        if (sheetState.error != null)
          Container(
            color: AppTheme.errorSurface,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, size: 14, color: AppTheme.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(sheetState.error!,
                      style: theme.textTheme.labelSmall?.copyWith(color: AppTheme.error),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        if (!sheetState.isLoading && sheetState.rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (value) => setState(() {}),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search ingredients or categories...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 20),
                            onPressed: () { _searchCtrl.clear(); setState(() {}); },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.filter_alt_rounded, size: 18, color: Colors.grey),
                    const SizedBox(width: 8),
                    Text('Category:', style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : Colors.black87)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedCategory,
                            isExpanded: true,
                            dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                            style: theme.textTheme.bodyMedium?.copyWith(
                                color: isDark ? Colors.white : Colors.black87),
                            items: categories.map((cat) => DropdownMenuItem<String>(
                                  value: cat, child: Text(cat))).toList(),
                            onChanged: (val) { if (val != null) setState(() => _selectedCategory = val); },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: filteredRows.isEmpty
                          ? null
                          : () => _showExportImageDialog(context, filteredRows, _displayDate(_selectedDate)),
                      icon: const Icon(Icons.image_rounded, size: 18),
                      label: const Text('Export Image'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: sheetState.isLoading
              ? const Center(child: CircularProgressIndicator())
              : sheetState.rows.isEmpty
                  ? _EmptyState(canManage: canManage,
                      onAdd: () => _showAddProductSheet(context))
                  : _KitchenDataTable(rows: filteredRows, canManage: canManage, isDark: isDark),
        ),
      ],
    );
  }

  void _showAddProductSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddIngredientSheet(
        onSave: (name, category, unit, minStock, parentId) async {
          await ref.read(kitchenSheetProvider.notifier).addProduct(
                name: name,
                categoryName: category,
                unit: unit,
                minimumStock: minStock,
                parentId: parentId,
              );
        },
      ),
    );
  }
}

// ─── Data Table ───────────────────────────────────────────────────────────────

class _KitchenDataTable extends ConsumerStatefulWidget {
  const _KitchenDataTable({
    required this.rows,
    required this.canManage,
    required this.isDark,
  });

  final List<KitchenDailyRow> rows;
  final bool canManage;
  final bool isDark;

  @override
  ConsumerState<_KitchenDataTable> createState() => _KitchenDataTableState();
}

class _KitchenDataTableState extends ConsumerState<_KitchenDataTable> {
  // We keep controllers per (rowIndex, fieldName) so they don't rebuild
  final Map<String, TextEditingController> _controllers = {};

  void _showEditProductSheet(KitchenDailyRow row) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddIngredientSheet(
        ingredient: row,
        onSave: (name, category, unit, minStock, parentId) async {
          await ref.read(kitchenSheetProvider.notifier).updateProduct(
                id: row.kitchenProductId,
                name: name,
                categoryName: category,
                unit: unit,
                minimumStock: minStock,
                parentId: parentId,
              );
        },
      ),
    );
  }

  Future<void> _confirmDelete(KitchenDailyRow row) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Ingredient?'),
        content: Text('Are you sure you want to delete "${row.name}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      try {
        await ref.read(kitchenSheetProvider.notifier).deleteProduct(row.kitchenProductId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppTheme.success,
              content: Text('"${row.name}" deleted successfully.'),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppTheme.error,
              content: Text('Failed to delete: $e'),
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(String productId, String field, double value) {
    final key = '${productId}_$field';
    return _controllers.putIfAbsent(key, () {
      final controller =
          TextEditingController(text: _fmt(value));
      return controller;
    });
  }

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = widget.isDark;
    final headerBg =
        isDark ? const Color(0xFF1C2236) : const Color(0xFFEEF2FF);
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.lightBorder;

    // Column widths
    final colWidths = <double>[
      40,  // No
      110, // Category
      160, // Product Name
      60,  // Unit
      90,  // Opening Stock
      90,  // Purchased
      80,  // C2S
      90,  // Available
      90,  // Used
      90,  // Waste
      90,  // Closing
      90,  // Min Stock
      140, // Remarks
      if (widget.canManage) 80, // Actions
    ];

    final headers = [
      'No', 'Category', 'Product Name', 'Unit',
      'Opening\nStock', 'Purchased', 'C2S', 'Available\nStock',
      'Sold /\nUsed', 'Waste /\nSpoiled', 'Closing\nStock',
      'Min\nStock', 'Remarks',
      if (widget.canManage) 'Actions',
    ];

    return Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header Row ──
              Container(
                color: headerBg,
                child: Row(
                  children: List.generate(headers.length, (i) {
                    return _HeaderCell(
                      label: headers[i],
                      width: colWidths[i],
                      borderColor: borderColor,
                      theme: theme,
                    );
                  }),
                ),
              ),
              // ── Data Rows ──
              ...List.generate(widget.rows.length, (rowIdx) {
                final row = widget.rows[rowIdx];
                final isEven = rowIdx.isEven;
                Color rowBg = isEven
                    ? (isDark ? AppTheme.darkSurface : Colors.white)
                    : (isDark
                        ? const Color(0xFF161B2C)
                        : const Color(0xFFF9FAFF));

                // Add a subtle background color shift for sub-products
                if (row.isSubProduct) {
                  rowBg = isDark
                      ? (isEven ? const Color(0xFF1E253A) : const Color(0xFF191F31))
                      : (isEven ? const Color(0xFFF1F3F9) : const Color(0xFFE8ECF5));
                }

                return Container(
                  color: rowBg,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // No
                      _ReadCell(
                        text: row.no ?? '',
                        width: colWidths[0],
                        borderColor: borderColor,
                        theme: theme,
                        align: TextAlign.center,
                        textColor: row.isSubProduct ? Colors.grey : null,
                      ),
                      // Category
                      _ReadCell(
                        text: row.isSubProduct ? '' : row.categoryName,
                        width: colWidths[1],
                        borderColor: borderColor,
                        theme: theme,
                      ),
                      // Product Name
                      _ReadCell(
                        text: row.isSubProduct ? '     ↳  ${row.name}' : row.name,
                        width: colWidths[2],
                        borderColor: borderColor,
                        theme: theme,
                        bold: !row.isSubProduct,
                        textColor: row.isSubProduct
                            ? (isDark ? Colors.white70 : Colors.black54)
                            : null,
                      ),
                      // Unit
                      _ReadCell(
                        text: row.unit,
                        width: colWidths[3],
                        borderColor: borderColor,
                        theme: theme,
                        align: TextAlign.center,
                        textColor: row.isSubProduct
                            ? (isDark ? Colors.white60 : Colors.black45)
                            : null,
                      ),
                      // Opening Stock (editable)
                      _EditableCell(
                        controller: _ctrl(row.kitchenProductId, 'openingStock', row.openingStock),
                        width: colWidths[4],
                        borderColor: borderColor,
                        enabled: widget.canManage,
                        onChanged: (v) {
                          final parsed = double.tryParse(v) ?? 0;
                          ref.read(kitchenSheetProvider.notifier)
                              .updateField(row.kitchenProductId, 'openingStock', parsed);
                        },
                      ),
                      // Purchased (editable for parent products only)
                      _EditableCell(
                        controller: _ctrl(row.kitchenProductId, 'purchased', row.purchased),
                        width: colWidths[5],
                        borderColor: borderColor,
                        enabled: widget.canManage && !row.isSubProduct,
                        onChanged: (v) {
                          final parsed = double.tryParse(v) ?? 0;
                          ref.read(kitchenSheetProvider.notifier)
                              .updateField(row.kitchenProductId, 'purchased', parsed);
                        },
                      ),
                      // C2S (editable for parent items to allow manual conversions, read-only for sub-ingredients)
                      if (!row.isSubProduct)
                        _EditableCell(
                          controller: _ctrl(row.kitchenProductId, 'c2s', row.c2s),
                          width: colWidths[6],
                          borderColor: borderColor,
                          enabled: widget.canManage,
                          allowNegative: true,
                          onChanged: (v) {
                            final parsed = double.tryParse(v) ?? 0;
                            ref.read(kitchenSheetProvider.notifier)
                                .updateField(row.kitchenProductId, 'c2s', parsed);
                          },
                        )
                      else
                        _C2sCell(
                          value: row.c2s,
                          width: colWidths[6],
                          borderColor: borderColor,
                          theme: theme,
                          isDark: isDark,
                        ),
                      // Available (derived, read-only)
                      _DerivedCell(
                        value: row.availableStock,
                        width: colWidths[7],
                        borderColor: borderColor,
                        theme: theme,
                        color: row.availableStock <= row.minimumStock
                            ? AppTheme.error
                            : AppTheme.success,
                        bgColor: row.availableStock <= row.minimumStock
                            ? AppTheme.errorSurface
                            : AppTheme.successSurface,
                        isDark: isDark,
                      ),
                      // Used (editable)
                      _EditableCell(
                        controller: _ctrl(row.kitchenProductId, 'used', row.used),
                        width: colWidths[8],
                        borderColor: borderColor,
                        enabled: widget.canManage,
                        onChanged: (v) {
                          final parsed = double.tryParse(v) ?? 0;
                          ref.read(kitchenSheetProvider.notifier)
                              .updateField(row.kitchenProductId, 'used', parsed);
                        },
                      ),
                      // Waste (editable)
                      _EditableCell(
                        controller: _ctrl(row.kitchenProductId, 'waste', row.waste),
                        width: colWidths[9],
                        borderColor: borderColor,
                        enabled: widget.canManage,
                        onChanged: (v) {
                          final parsed = double.tryParse(v) ?? 0;
                          ref.read(kitchenSheetProvider.notifier)
                              .updateField(row.kitchenProductId, 'waste', parsed);
                        },
                      ),
                      // Closing (derived)
                      _DerivedCell(
                        value: row.closingStock,
                        width: colWidths[10],
                        borderColor: borderColor,
                        theme: theme,
                        color: row.closingStock <= row.minimumStock
                            ? AppTheme.error
                            : AppTheme.success,
                        bgColor: row.closingStock <= row.minimumStock
                            ? AppTheme.errorSurface
                            : AppTheme.successSurface,
                        isDark: isDark,
                      ),
                      // Min Stock
                      _ReadCell(
                        text: _fmt(row.minimumStock),
                        width: colWidths[11],
                        borderColor: borderColor,
                        theme: theme,
                        align: TextAlign.center,
                      ),
                      // Remarks (editable text)
                      _RemarksCell(
                        initialValue: row.remarks,
                        width: colWidths[12],
                        borderColor: borderColor,
                        enabled: widget.canManage,
                        onChanged: (v) => ref
                            .read(kitchenSheetProvider.notifier)
                            .updateRemarks(row.kitchenProductId, v),
                      ),
                      if (widget.canManage)
                        _ActionsCell(
                          width: colWidths[13],
                          borderColor: borderColor,
                          onEdit: () => _showEditProductSheet(row),
                          onDelete: () => _confirmDelete(row),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}


// ─── Cell Widgets ─────────────────────────────────────────────────────────────

class _ActionsCell extends StatelessWidget {
  const _ActionsCell({
    required this.width,
    required this.borderColor,
    required this.onEdit,
    required this.onDelete,
  });

  final double width;
  final Color borderColor;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 48,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.info),
            onPressed: onEdit,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Edit Ingredient',
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppTheme.error),
            onPressed: onDelete,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Delete Ingredient',
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.label,
    required this.width,
    required this.borderColor,
    required this.theme,
  });

  final String label;
  final double width;
  final Color borderColor;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppTheme.primary,
          height: 1.3,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ReadCell extends StatelessWidget {
  const _ReadCell({
    required this.text,
    required this.width,
    required this.borderColor,
    required this.theme,
    this.align = TextAlign.left,
    this.bold = false,
    this.textColor,
  });

  final String text;
  final double width;
  final Color borderColor;
  final ThemeData theme;
  final TextAlign align;
  final bool bold;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      alignment: align == TextAlign.center
          ? Alignment.center
          : Alignment.centerLeft,
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
          color: textColor,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _DerivedCell extends StatelessWidget {
  const _DerivedCell({
    required this.value,
    required this.width,
    required this.borderColor,
    required this.theme,
    required this.color,
    required this.bgColor,
    required this.isDark,
  });

  final double value;
  final double width;
  final Color borderColor;
  final ThemeData theme;
  final Color color;
  final Color bgColor;
  final bool isDark;

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 48,
      decoration: BoxDecoration(
        color: isDark ? color.withOpacity(0.12) : bgColor,
        border: Border(right: BorderSide(color: borderColor)),
      ),
      alignment: Alignment.center,
      child: Text(
        _fmt(value),
        style: theme.textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _C2sCell extends StatelessWidget {
  const _C2sCell({
    required this.value,
    required this.width,
    required this.borderColor,
    required this.theme,
    required this.isDark,
  });

  final double value;
  final double width;
  final Color borderColor;
  final ThemeData theme;
  final bool isDark;

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    Color textColor = isDark ? Colors.white38 : Colors.black38;
    String display = '-';

    if (value > 0) {
      textColor = AppTheme.success;
      display = '+${_fmt(value)}';
    } else if (value < 0) {
      textColor = AppTheme.warning;
      display = _fmt(value);
    }

    return Container(
      width: width,
      height: 48,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      alignment: Alignment.center,
      child: Text(
        display,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: value != 0 ? FontWeight.bold : FontWeight.normal,
          color: textColor,
        ),
      ),
    );
  }
}

class _EditableCell extends StatelessWidget {
  const _EditableCell({
    required this.controller,
    required this.width,
    required this.borderColor,
    required this.onChanged,
    this.enabled = true,
    this.allowNegative = false,
  });

  final TextEditingController controller;
  final double width;
  final Color borderColor;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final bool allowNegative;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 48,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.numberWithOptions(
          decimal: true,
          signed: allowNegative,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            allowNegative ? RegExp(r'^-?\d*\.?\d*') : RegExp(r'^\d*\.?\d*'),
          ),
        ],
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13),
        onChanged: onChanged,
        decoration: InputDecoration(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
          ),
          filled: true,
          fillColor: Colors.transparent,
          isDense: true,
        ),
      ),
    );
  }
}

class _RemarksCell extends StatefulWidget {
  const _RemarksCell({
    required this.initialValue,
    required this.width,
    required this.borderColor,
    required this.onChanged,
    this.enabled = true,
  });

  final String initialValue;
  final double width;
  final Color borderColor;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  State<_RemarksCell> createState() => _RemarksCellState();
}

class _RemarksCellState extends State<_RemarksCell> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(covariant _RemarksCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      _ctrl.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _showRemarksDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final ctrl = TextEditingController(text: _ctrl.text);
        return AlertDialog(
          title: const Text('Remarks'),
          content: widget.enabled
              ? TextField(
                  controller: ctrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'Enter remarks here...',
                    border: OutlineInputBorder(),
                  ),
                )
              : SingleChildScrollView(
                  child: Text(_ctrl.text),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(widget.enabled ? 'Cancel' : 'Close'),
            ),
            if (widget.enabled)
              FilledButton(
                onPressed: () {
                  final newValue = ctrl.text.trim();
                  setState(() {
                    _ctrl.text = newValue;
                  });
                  widget.onChanged(newValue);
                  Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.borderColor;
    return Container(
      width: widget.width,
      height: 48,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: TextField(
        controller: _ctrl,
        enabled: widget.enabled,
        maxLines: 1,
        style: const TextStyle(fontSize: 12),
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          hintText: 'Optional…',
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          suffixIcon: GestureDetector(
            onTap: () => _showRemarksDialog(context),
            child: const Icon(Icons.zoom_in_rounded, size: 16, color: Colors.grey),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
          ),
          filled: true,
          fillColor: Colors.transparent,
          isDense: true,
        ),
      ),
    );
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.canManage, required this.onAdd});

  final bool canManage;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppTheme.infoSurface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.soup_kitchen_outlined,
                  size: 38, color: AppTheme.info),
            ),
            const SizedBox(height: 18),
            Text('No ingredients found',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              canManage
                  ? 'Add kitchen ingredients to start tracking daily stock.'
                  : 'Ask a manager to add ingredients first.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (canManage) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Ingredient'),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.info),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddIngredientSheet extends ConsumerStatefulWidget {
  const _AddIngredientSheet({
    required this.onSave,
    this.ingredient,
  });

  final Future<void> Function(
      String name, String category, String unit, double minStock, String? parentId) onSave;
  final KitchenDailyRow? ingredient;

  @override
  ConsumerState<_AddIngredientSheet> createState() => _AddIngredientSheetState();
}

class _AddIngredientSheetState extends ConsumerState<_AddIngredientSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _minStockCtrl;
  String _unit = 'kg';
  String? _selectedParentId;
  bool _saving = false;

  final _units = ['kg', 'grams', 'Liters', 'ml', 'Packs', 'Pieces', 'Bottles'];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.ingredient?.name ?? '');
    _categoryCtrl = TextEditingController(text: widget.ingredient?.categoryName ?? '');
    _minStockCtrl = TextEditingController(text: widget.ingredient?.minimumStock.toString() ?? '0');
    final initialUnit = widget.ingredient?.unit ?? 'kg';
    if (!_units.contains(initialUnit)) {
      _units.add(initialUnit);
    }
    _unit = initialUnit;
    _selectedParentId = widget.ingredient?.parentId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _minStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadExcel() async {
    setState(() => _saving = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) {
        setState(() => _saving = false);
        return;
      }

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        throw Exception('Could not read file data.');
      }

      final response = await ref
          .read(kitchenSheetProvider.notifier)
          .uploadExcel(bytes, file.name);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.success,
            content: Text(
              'Import completed: ${response['imported']} new, ${response['updated']} updated, ${response['skipped']} skipped.',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Upload failed: $e', style: const TextStyle(color: Colors.white)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final theme = Theme.of(context);

    final parentProducts = ref
        .watch(kitchenSheetProvider)
        .rows
        .where((r) => !r.isSubProduct)
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottom + 16),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.ingredient != null ? 'Edit Kitchen Ingredient' : 'Add Kitchen Ingredient',
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                widget.ingredient != null
                    ? 'Update the details for this ingredient.'
                    : 'New ingredient will appear in all daily log sheets.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Ingredient Name *'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: TextEditingController(
                  text: _selectedParentId == null
                      ? 'None (This is a main ingredient)'
                      : parentProducts
                          .firstWhere((p) => p.kitchenProductId == _selectedParentId,
                              orElse: () => parentProducts.first)
                          .name,
                ),
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Parent Ingredient (Optional)',
                  hintText: 'Tap to select parent...',
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedParentId != null)
                        IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 20),
                          onPressed: () {
                            setState(() {
                              _selectedParentId = null;
                            });
                          },
                        ),
                      const Icon(Icons.arrow_drop_down_rounded, size: 28),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
                onTap: () => _showParentPicker(context, parentProducts),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _categoryCtrl,
                decoration: const InputDecoration(
                  labelText: 'Category *',
                  hintText: 'e.g. Meat, Dairy, Vegetable',
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _minStockCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Min Stock'),
                      validator: (v) {
                        final parsed = double.tryParse(v ?? '');
                        if (parsed == null || parsed < 0) return 'Invalid';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _unit,
                      decoration: const InputDecoration(labelText: 'Unit *'),
                      items: _units
                          .map((u) =>
                              DropdownMenuItem(value: u, child: Text(u)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _unit = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.info,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(_saving
                      ? 'Saving…'
                      : widget.ingredient != null
                          ? 'Save Changes'
                          : 'Save Ingredient'),
                ),
              ),
              if (widget.ingredient == null) ...[
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text('OR', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickAndUploadExcel,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('Import from Excel / CSV'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: AppTheme.info),
                      foregroundColor: AppTheme.info,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    'Supported formats: .xlsx, .xls, .csv\nHeader columns: Name, Category, Unit, Min Stock',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey, height: 1.4),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        _nameCtrl.text.trim(),
        _categoryCtrl.text.trim(),
        _unit,
        double.tryParse(_minStockCtrl.text) ?? 0,
        _selectedParentId,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showParentPicker(BuildContext context, List<KitchenDailyRow> parentProducts) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return _ParentIngredientSearchPicker(
          parentProducts: parentProducts,
          onSelected: (selectedProduct) {
            setState(() {
              if (selectedProduct == null) {
                _selectedParentId = null;
              } else {
                _selectedParentId = selectedProduct.kitchenProductId;
                _categoryCtrl.text = selectedProduct.categoryName;
              }
            });
          },
        );
      },
    );
  }
}

class _ParentIngredientSearchPicker extends StatefulWidget {
  const _ParentIngredientSearchPicker({
    required this.parentProducts,
    required this.onSelected,
  });

  final List<KitchenDailyRow> parentProducts;
  final ValueChanged<KitchenDailyRow?> onSelected;

  @override
  State<_ParentIngredientSearchPicker> createState() =>
      __ParentIngredientSearchPickerState();
}

class __ParentIngredientSearchPickerState
    extends State<_ParentIngredientSearchPicker> {
  final _searchCtrl = TextEditingController();
  List<KitchenDailyRow> _filteredList = [];

  @override
  void initState() {
    super.initState();
    _filteredList = widget.parentProducts;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _filter(String query) {
    final clean = query.trim().toLowerCase();
    setState(() {
      if (clean.isEmpty) {
        _filteredList = widget.parentProducts;
      } else {
        _filteredList = widget.parentProducts
            .where((p) =>
                p.name.toLowerCase().contains(clean) ||
                p.categoryName.toLowerCase().contains(clean))
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.7,
      ),
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Select Parent Ingredient',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            onChanged: _filter,
            decoration: InputDecoration(
              hintText: 'Search main ingredients...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        _filter('');
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  title: const Text('None (This is a main ingredient)'),
                  leading: const Icon(Icons.remove_circle_outline_rounded, color: Colors.grey),
                  onTap: () {
                    widget.onSelected(null);
                    Navigator.pop(context);
                  },
                ),
                const Divider(),
                ...List.generate(_filteredList.length, (idx) {
                  final p = _filteredList[idx];
                  return ListTile(
                    title: Text(p.name),
                    subtitle: Text(p.categoryName, style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey)),
                    trailing: Text(p.unit, style: theme.textTheme.bodySmall),
                    onTap: () {
                      widget.onSelected(p);
                      Navigator.pop(context);
                    },
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Image Export Helpers & Widgets ──────────────────────────────────────────

void _showExportImageDialog(
    BuildContext context, List<KitchenDailyRow> rows, String dateStr) {
  showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _ExportImageModal(
      rows: rows,
      dateStr: dateStr,
    ),
  );
}

class _ExportImageModal extends StatefulWidget {
  const _ExportImageModal({
    required this.rows,
    required this.dateStr,
  });

  final List<KitchenDailyRow> rows;
  final String dateStr;

  @override
  State<_ExportImageModal> createState() => _ExportImageModalState();
}

class _ExportImageModalState extends State<_ExportImageModal> {
  late final List<List<KitchenDailyRow>> _chunks;
  late final List<GlobalKey> _boundaryKeys;
  int _selectedPageIndex = 0;
  bool _isExporting = false;

  static const int _itemsPerPage = 15;

  @override
  void initState() {
    super.initState();
    _chunks = [];
    for (var i = 0; i < widget.rows.length; i += _itemsPerPage) {
      final end = (i + _itemsPerPage < widget.rows.length)
          ? i + _itemsPerPage
          : widget.rows.length;
      _chunks.add(widget.rows.sublist(i, end));
    }
    if (_chunks.isEmpty) {
      _chunks.add([]);
    }
    _boundaryKeys = List.generate(_chunks.length, (_) => GlobalKey());
  }

  Future<Uint8List?> _capturePng(int index) async {
    try {
      if (_selectedPageIndex != index) {
        setState(() {
          _selectedPageIndex = index;
        });
        await Future.delayed(const Duration(milliseconds: 300));
      } else {
        await Future.delayed(const Duration(milliseconds: 150));
      }

      final key = _boundaryKeys[index];
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;

      if (boundary == null) {
        debugPrint('Capture error: boundary null for index $index');
        return null;
      }

      if (boundary.debugNeedsPaint) {
        await Future.delayed(const Duration(milliseconds: 200));
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e, stack) {
      debugPrint('Error capturing PNG: $e\n$stack');
      return null;
    }
  }

  Future<void> _saveSingleImage(int index) async {
    setState(() => _isExporting = true);
    try {
      final pngBytes = await _capturePng(index);
      if (pngBytes == null) {
        throw Exception('Could not render image bytes. Please try again.');
      }
      final startItem = index * _itemsPerPage + 1;
      final endItem = (index + 1) * _itemsPerPage > widget.rows.length
          ? widget.rows.length
          : (index + 1) * _itemsPerPage;
      final cleanDate = widget.dateStr.replaceAll(RegExp(r'[^\w\-]'), '_');
      final fileName =
          'Stock_Tracking_${cleanDate}_Part_${index + 1}_Items_${startItem}_to_${endItem}.png';

      final resultMsg =
          await downloadOrSaveFile(bytes: pngBytes, fileName: fileName);
      if (mounted && resultMsg != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.success,
            duration: const Duration(seconds: 4),
            content: Text('Part ${index + 1} downloaded to your Downloads folder!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Export failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _saveAllImages() async {
    setState(() => _isExporting = true);
    try {
      int success = 0;
      final cleanDate = widget.dateStr.replaceAll(RegExp(r'[^\w\-]'), '_');
      for (int i = 0; i < _chunks.length; i++) {
        final pngBytes = await _capturePng(i);
        if (pngBytes != null) {
          final startItem = i * _itemsPerPage + 1;
          final endItem = (i + 1) * _itemsPerPage > widget.rows.length
              ? widget.rows.length
              : (i + 1) * _itemsPerPage;
          final fileName =
              'Stock_Tracking_${cleanDate}_Part_${i + 1}_Items_${startItem}_to_${endItem}.png';
          final result =
              await downloadOrSaveFile(bytes: pngBytes, fileName: fileName);
          if (result != null) success++;
          await Future.delayed(const Duration(milliseconds: 400));
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.success,
            duration: const Duration(seconds: 5),
            content: Text(
                'Successfully downloaded $success of ${_chunks.length} image(s) to your Downloads folder!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Batch export failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 1000,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Bar
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.image_outlined,
                      color: AppTheme.primary, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Export Raw Stock Images',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${widget.rows.length} items divided into ${_chunks.length} image(s) (15 items max per image).',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Page Selector Chips / Tabs
            if (_chunks.length > 1)
              SingleChildScrollView(
                primary: false,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_chunks.length, (idx) {
                    final start = idx * _itemsPerPage + 1;
                    final end = (idx + 1) * _itemsPerPage > widget.rows.length
                        ? widget.rows.length
                        : (idx + 1) * _itemsPerPage;
                    final isSelected = _selectedPageIndex == idx;

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('Part ${idx + 1} (Items $start - $end)'),
                        selected: isSelected,
                        selectedColor: AppTheme.primary,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : (isDark ? Colors.white70 : Colors.black87),
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (_) {
                          setState(() {
                            _selectedPageIndex = idx;
                          });
                        },
                      ),
                    );
                  }),
                ),
              ),

            const SizedBox(height: 12),

            // Interactive Preview Area
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? AppTheme.darkBorder
                        : AppTheme.lightBorder,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: InteractiveViewer(
                        constrained: false,
                        boundaryMargin: const EdgeInsets.all(40),
                        minScale: 0.2,
                        maxScale: 3.0,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: IndexedStack(
                            index: _selectedPageIndex,
                            children: List.generate(_chunks.length, (idx) {
                              return RepaintBoundary(
                                key: _boundaryKeys[idx],
                                child: Material(
                                  color: Colors.transparent,
                                  child: _StockTrackingReportTableCard(
                                    chunk: _chunks[idx],
                                    pageIndex: idx,
                                    totalPages: _chunks.length,
                                    dateStr: widget.dateStr,
                                    totalItems: widget.rows.length,
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.6),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.zoom_in_rounded,
                                size: 14, color: Colors.white70),
                            SizedBox(width: 4),
                            Text(
                              'Pinch or scroll to zoom',
                              style: TextStyle(
                                  color: Colors.white, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

                // Action Controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _isExporting
                          ? null
                          : () => _saveSingleImage(_selectedPageIndex),
                      icon: const Icon(Icons.file_download_rounded, size: 18),
                      label: Text('Save Part ${_selectedPageIndex + 1} Image'),
                    ),
                    if (_chunks.length > 1) ...[
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: _isExporting ? null : _saveAllImages,
                        icon: _isExporting
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.photo_library_rounded,
                                size: 18),
                        label: Text(_isExporting
                            ? 'Exporting…'
                            : 'Save All (${_chunks.length} Images)'),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primary),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      }
    }

class _StockTrackingReportTableCard extends StatelessWidget {
  const _StockTrackingReportTableCard({
    required this.chunk,
    required this.pageIndex,
    required this.totalPages,
    required this.dateStr,
    required this.totalItems,
  });

  final List<KitchenDailyRow> chunk;
  final int pageIndex;
  final int totalPages;
  final String dateStr;
  final int totalItems;

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final startNo = pageIndex * 15 + 1;
    final endNo = startNo + chunk.length - 1;

    final colWidths = <double>[
      40,  // No
      70,  // Category (-40)
      120, // Item Name (-40)
      55,  // Unit
      80,  // Opening Stock
      70,  // Purchase (-20)
      65,  // C2S
      85,  // Available Stock
      70,  // Sold / Used (-20)
      75,  // Waste / Spoiled (-20)
      80,  // Closing Stock
      105, // Remark
    ];

    final headers = [
      'No',
      'Category',
      'Item Name',
      'Unit',
      'Opening\nStock',
      'Purchase',
      'C2S',
      'Available\nStock',
      'Sold /\nUsed',
      'Waste /\nSpoiled',
      'Closing\nStock',
      'Remark',
    ];

    final innerGridWidth = colWidths.reduce((a, b) => a + b);
    final tableWidth = innerGridWidth + 48.0;

    return Container(
      width: tableWidth,
      padding: const EdgeInsets.all(24),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'KRUBKRONG ERP — RAW STOCK TRACKING',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Daily Kitchen Inventory Log • Date: $dateStr',
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'PART ${pageIndex + 1} OF $totalPages (Items $startNo - $endNo)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Table Grid (Landscape layout with antiAlias clipping)
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFCBD5E1), width: 1),
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                children: [
                  // Table Header Row
                  Container(
                    color: const Color(0xFF334155),
                    child: Row(
                      children: List.generate(headers.length, (i) {
                        return Container(
                          width: colWidths[i],
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 12),
                          decoration: const BoxDecoration(
                            border: Border(
                              right: BorderSide(color: Color(0xFF475569)),
                            ),
                          ),
                          child: Text(
                            headers[i],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              height: 1.2,
                            ),
                          ),
                        );
                      }),
                    ),
                  ),

                // Data Rows
                ...List.generate(chunk.length, (idx) {
                  final row = chunk[idx];
                  final isEven = idx.isEven;
                  final rowBg = isEven ? Colors.white : const Color(0xFFF8FAFC);

                  return Container(
                    decoration: BoxDecoration(
                      color: rowBg,
                      border: const Border(
                        top: BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // No
                        _cardCell(row.no ?? '', colWidths[0],
                            align: TextAlign.center, isSub: row.isSubProduct),
                        // Category
                        _cardCell(row.isSubProduct ? '' : row.categoryName,
                            colWidths[1]),
                        // Product Name / Item Name
                        _cardCell(
                          row.isSubProduct ? '   ↳ ${row.name}' : row.name,
                          colWidths[2],
                          bold: !row.isSubProduct,
                        ),
                        // Unit
                        _cardCell(row.unit, colWidths[3],
                            align: TextAlign.center),
                        // Opening Stock
                        _cardCell(_fmt(row.openingStock), colWidths[4],
                            align: TextAlign.center),
                        // Purchase
                        _cardCell(_fmt(row.purchased), colWidths[5],
                            align: TextAlign.center),
                        // C2S
                        _cardCell(
                          row.c2s > 0
                              ? '+${_fmt(row.c2s)}'
                              : (row.c2s < 0 ? _fmt(row.c2s) : '-'),
                          colWidths[6],
                          align: TextAlign.center,
                          color: row.c2s > 0
                              ? const Color(0xFF16A34A)
                              : (row.c2s < 0 ? const Color(0xFFD97706) : Colors.black54),
                          bold: row.c2s != 0,
                        ),
                        // Available Stock
                        _cardCell(
                          _fmt(row.availableStock),
                          colWidths[7],
                          align: TextAlign.center,
                          color: row.availableStock <= row.minimumStock
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF16A34A),
                          bold: true,
                        ),
                        // Sold / Used
                        _cardCell(_fmt(row.used), colWidths[8],
                            align: TextAlign.center),
                        // Waste / Spoiled
                        _cardCell(
                          _fmt(row.waste),
                          colWidths[9],
                          align: TextAlign.center,
                          color: row.waste > 0
                              ? const Color(0xFFE11D48)
                              : Colors.black87,
                        ),
                        // Closing Stock
                        _cardCell(
                          _fmt(row.closingStock),
                          colWidths[10],
                          align: TextAlign.center,
                          color: row.closingStock <= row.minimumStock
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF16A34A),
                          bold: true,
                        ),
                        // Remark
                        _cardCell(
                          row.remarks.trim().isEmpty ? '-' : row.remarks,
                          colWidths[11],
                          color: const Color(0xFF475569),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
          const SizedBox(height: 14),

          // Footer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total Items on this page: ${chunk.length} / $totalItems items',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
              ),
              Text(
                'Page ${pageIndex + 1} of $totalPages',
                style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cardCell(
    String text,
    double width, {
    TextAlign align = TextAlign.left,
    bool bold = false,
    Color color = Colors.black87,
    bool isSub = false,
  }) {
    return Container(
      width: width,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: const BoxDecoration(
        border: Border(
          right: BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      alignment: align == TextAlign.center ? Alignment.center : Alignment.centerLeft,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          color: isSub ? Colors.grey[600] : color,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
