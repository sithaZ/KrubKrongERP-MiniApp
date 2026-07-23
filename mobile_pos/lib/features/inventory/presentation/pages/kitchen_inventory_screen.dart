import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../core/core.dart';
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
      'Opening\nStock', 'Purchased', 'Available\nStock',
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
                        text: row.no != null ? '${row.no}' : '',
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
                      // Purchased (editable)
                      _EditableCell(
                        controller: _ctrl(row.kitchenProductId, 'purchased', row.purchased),
                        width: colWidths[5],
                        borderColor: borderColor,
                        enabled: widget.canManage,
                        onChanged: (v) {
                          final parsed = double.tryParse(v) ?? 0;
                          ref.read(kitchenSheetProvider.notifier)
                              .updateField(row.kitchenProductId, 'purchased', parsed);
                        },
                      ),
                      // Available (derived, read-only)
                      _DerivedCell(
                        value: row.availableStock,
                        width: colWidths[6],
                        borderColor: borderColor,
                        theme: theme,
                        color: AppTheme.info,
                        bgColor: AppTheme.infoSurface,
                        isDark: isDark,
                      ),
                      // Used (editable)
                      _EditableCell(
                        controller: _ctrl(row.kitchenProductId, 'used', row.used),
                        width: colWidths[7],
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
                        width: colWidths[8],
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
                        width: colWidths[9],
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
                        width: colWidths[10],
                        borderColor: borderColor,
                        theme: theme,
                        align: TextAlign.center,
                      ),
                      // Remarks (editable text)
                      _RemarksCell(
                        initialValue: row.remarks,
                        width: colWidths[11],
                        borderColor: borderColor,
                        enabled: widget.canManage,
                        onChanged: (v) => ref
                            .read(kitchenSheetProvider.notifier)
                            .updateRemarks(row.kitchenProductId, v),
                      ),
                      if (widget.canManage)
                        _ActionsCell(
                          width: colWidths[12],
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

class _EditableCell extends StatelessWidget {
  const _EditableCell({
    required this.controller,
    required this.width,
    required this.borderColor,
    required this.onChanged,
    this.enabled = true,
  });

  final TextEditingController controller;
  final double width;
  final Color borderColor;
  final ValueChanged<String> onChanged;
  final bool enabled;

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
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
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
