import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/core.dart';
import '../../domain/entities/kitchen_daily_row.dart';
import '../../domain/entities/kitchen_stock_in.dart';
import '../providers/kitchen_inventory_provider.dart';

/// The Stock-In tab content — shows existing stock-in entries for the date
/// and provides a form to add new stock-in entries.
class KitchenStockInTab extends ConsumerStatefulWidget {
  const KitchenStockInTab({
    super.key,
    required this.date,
    required this.canManage,
  });

  final String date;
  final bool canManage;

  @override
  ConsumerState<KitchenStockInTab> createState() => _KitchenStockInTabState();
}

class _KitchenStockInTabState extends ConsumerState<KitchenStockInTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(kitchenStockInProvider.notifier).loadStockIns(widget.date);
    });
  }

  @override
  void didUpdateWidget(covariant KitchenStockInTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date) {
      ref.read(kitchenStockInProvider.notifier).loadStockIns(widget.date);
    }
  }

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  void _showAddStockInSheet() {
    final sheetRows = ref.read(kitchenSheetProvider).rows;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddStockInSheet(
        date: widget.date,
        allIngredients: sheetRows,
      ),
    );
  }

  Future<void> _confirmDelete(KitchenStockIn entry) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Stock-In?'),
        content: Text(
          'Delete the purchase of ${_fmt(entry.quantity)} ${entry.stockInUnit} '
          '"${entry.productName}"?',
        ),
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
        await ref.read(kitchenStockInProvider.notifier).deleteStockIn(entry.id);
        // Also reload daily sheet so purchased values refresh
        await ref.read(kitchenSheetProvider.notifier).loadSheet(widget.date);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.success,
              content: Text('Stock-in deleted.', style: TextStyle(color: Colors.white)),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppTheme.error,
              content: Text('Failed: $e', style: const TextStyle(color: Colors.white)),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stockInState = ref.watch(kitchenStockInProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    if (stockInState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (stockInState.entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2_outlined,
                size: 64, color: isDark ? Colors.white24 : Colors.black12),
            const SizedBox(height: 12),
            Text(
              'No stock-in entries for this date',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
            if (widget.canManage) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _showAddStockInSheet,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Stock In'),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.info),
              ),
            ],
          ],
        ),
      );
    }

    // Build the stock-in entries table
    final entries = stockInState.entries;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.lightBorder;
    final headerBg = isDark ? const Color(0xFF1C2236) : const Color(0xFFEEF2FF);

    return Column(
      children: [
        // Add button row
        if (widget.canManage)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FilledButton.icon(
                  onPressed: _showAddStockInSheet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Stock In'),
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.info),
                ),
              ],
            ),
          ),

        // Table
        Expanded(
          child: Scrollbar(
            thumbVisibility: true,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Container(
                      color: headerBg,
                      child: Row(
                        children: [
                          _cell('No', 40, borderColor, theme, isHeader: true),
                          _cell('Category', 100, borderColor, theme, isHeader: true),
                          _cell('Product Name', 150, borderColor, theme, isHeader: true),
                          _cell('Unit', 60, borderColor, theme, isHeader: true),
                          _cell('Unit Price\n(៛)', 90, borderColor, theme, isHeader: true),
                          _cell('Qty', 60, borderColor, theme, isHeader: true),
                          _cell('Total\n(៛)', 100, borderColor, theme, isHeader: true),
                          _cell('Total\n(\$)', 100, borderColor, theme, isHeader: true),
                          _cell('Remark', 120, borderColor, theme, isHeader: true),
                          _cell('C2S', 120, borderColor, theme, isHeader: true),
                          if (widget.canManage)
                            _cell('', 50, borderColor, theme, isHeader: true),
                        ],
                      ),
                    ),

                    // Data rows
                    ...entries.asMap().entries.map((entry) {
                      final i = entry.key;
                      final e = entry.value;
                      final rowBg = i.isEven
                          ? (isDark ? const Color(0xFF0F172A) : Colors.white)
                          : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC));

                      final c2sText = e.subDistributions.isNotEmpty
                          ? e.subDistributions
                              .map((s) => '${s.name}: ${_fmt(s.quantity)} ${s.unit}')
                              .join(', ')
                          : '${_fmt(e.c2sQuantity)} ${e.c2sUnit}';

                      return Container(
                        color: rowBg,
                        child: Row(
                          children: [
                            _cell('${i + 1}', 40, borderColor, theme),
                            _cell(e.categoryName, 100, borderColor, theme),
                            _cell(e.productName, 150, borderColor, theme, bold: true),
                            _cell(e.stockInUnit, 60, borderColor, theme, align: TextAlign.center),
                            _cell(
                              e.unitPriceRiel > 0 ? _fmt(e.unitPriceRiel) : (e.unitPriceDollar > 0 ? '\$${_fmt(e.unitPriceDollar)}' : '-'),
                              90, borderColor, theme,
                              align: TextAlign.right,
                            ),
                            _cell(_fmt(e.quantity), 60, borderColor, theme, align: TextAlign.center),
                            _cell(
                              e.totalPriceRiel > 0 ? _fmt(e.totalPriceRiel) : '-',
                              100, borderColor, theme,
                              align: TextAlign.right,
                              color: AppTheme.info,
                            ),
                            _cell(
                              e.totalPriceDollar > 0 ? '\$${_fmt(e.totalPriceDollar)}' : '-',
                              100, borderColor, theme,
                              align: TextAlign.right,
                              color: AppTheme.success,
                            ),
                            _cell(e.remark.isEmpty ? '-' : e.remark, 120, borderColor, theme),
                            _cell(c2sText, 120, borderColor, theme,
                              color: AppTheme.primary,
                            ),
                            if (widget.canManage)
                              Container(
                                width: 50,
                                height: 44,
                                decoration: BoxDecoration(
                                  border: Border(right: BorderSide(color: borderColor)),
                                ),
                                child: IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppTheme.error),
                                  onPressed: () => _confirmDelete(e),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _cell(
    String text,
    double width,
    Color borderColor,
    ThemeData theme, {
    bool isHeader = false,
    bool bold = false,
    TextAlign align = TextAlign.left,
    Color? color,
  }) {
    return Container(
      width: width,
      height: isHeader ? 48 : 44,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: borderColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      alignment: align == TextAlign.right
          ? Alignment.centerRight
          : align == TextAlign.center
              ? Alignment.center
              : Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: (isHeader
                ? theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700)
                : theme.textTheme.labelMedium)
            ?.copyWith(
          fontWeight: bold ? FontWeight.w600 : null,
          color: color,
        ),
      ),
    );
  }
}

// ─── Add Stock-In Sheet ──────────────────────────────────────────────────────

class _AddStockInSheet extends ConsumerStatefulWidget {
  const _AddStockInSheet({
    required this.date,
    required this.allIngredients,
  });

  final String date;
  final List<KitchenDailyRow> allIngredients;

  @override
  ConsumerState<_AddStockInSheet> createState() => _AddStockInSheetState();
}

class _AddStockInSheetState extends ConsumerState<_AddStockInSheet> {
  final _formKey = GlobalKey<FormState>();
  KitchenDailyRow? _selectedProduct;
  final _qtyCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _priceRielCtrl = TextEditingController(text: '0');
  final _priceDollarCtrl = TextEditingController(text: '0');
  final _remarkCtrl = TextEditingController();
  final _c2sQtyCtrl = TextEditingController();
  bool _saving = false;

  // Sub-ingredient C2S controllers: map of productId -> qty controller
  final Map<String, TextEditingController> _subC2sControllers = {};

  /// Get only parent (non-sub) ingredients for the product picker
  List<KitchenDailyRow> get _parentIngredients =>
      widget.allIngredients.where((r) => !r.isSubProduct).toList();

  /// Get sub-ingredients of the selected parent
  List<KitchenDailyRow> get _subIngredients {
    if (_selectedProduct == null) return [];
    return widget.allIngredients
        .where((r) => r.isSubProduct && r.parentId == _selectedProduct!.kitchenProductId)
        .toList();
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _unitCtrl.dispose();
    _priceRielCtrl.dispose();
    _priceDollarCtrl.dispose();
    _remarkCtrl.dispose();
    _c2sQtyCtrl.dispose();
    for (final c in _subC2sControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onProductSelected(KitchenDailyRow? product) {
    setState(() {
      _selectedProduct = product;
      if (product != null) {
        _unitCtrl.text = product.unit;
        _c2sQtyCtrl.text = '';
      }
      // Reset sub controllers
      for (final c in _subC2sControllers.values) {
        c.dispose();
      }
      _subC2sControllers.clear();
      // Create controllers for sub-ingredients
      for (final sub in _subIngredients) {
        _subC2sControllers[sub.kitchenProductId] = TextEditingController();
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedProduct == null) return;

    setState(() => _saving = true);
    try {
      final subs = _subIngredients;
      final subDistributions = subs.map((sub) {
        final qty = double.tryParse(
                _subC2sControllers[sub.kitchenProductId]?.text ?? '') ??
            0;
        return SubDistribution(
          kitchenProductId: sub.kitchenProductId,
          name: sub.name,
          quantity: qty,
          unit: sub.unit,
        );
      }).where((s) => s.quantity > 0).toList();

      await ref.read(kitchenStockInProvider.notifier).createStockIn(
            kitchenProductId: _selectedProduct!.kitchenProductId,
            date: widget.date,
            stockInUnit: _unitCtrl.text.trim(),
            quantity: double.tryParse(_qtyCtrl.text) ?? 0,
            c2sQuantity: double.tryParse(_c2sQtyCtrl.text) ?? 0,
            c2sUnit: _selectedProduct!.unit,
            unitPriceRiel: double.tryParse(_priceRielCtrl.text) ?? 0,
            unitPriceDollar: double.tryParse(_priceDollarCtrl.text) ?? 0,
            remark: _remarkCtrl.text.trim(),
            subDistributions: subDistributions,
          );

      // Also refresh the daily sheet so purchased values update
      await ref.read(kitchenSheetProvider.notifier).loadSheet(widget.date);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text('Stock-in saved!', style: TextStyle(color: Colors.white)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Failed: $e', style: const TextStyle(color: Colors.white)),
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
    final isDark = theme.brightness == Brightness.dark;
    final subs = _subIngredients;
    final hasSubs = subs.isNotEmpty;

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
                'New Stock-In Entry',
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Record a purchase. C2S will update the daily stock tracking.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),

              // ── Product Picker ──
              Text('Select Ingredient', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder,
                  ),
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedProduct?.kitchenProductId,
                    hint: const Text('Choose an ingredient...'),
                    isExpanded: true,
                    dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    items: _parentIngredients.map((p) {
                      return DropdownMenuItem<String>(
                        value: p.kitchenProductId,
                        child: Text('${p.name} (${p.categoryName})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        final product = _parentIngredients
                            .firstWhere((p) => p.kitchenProductId == val);
                        _onProductSelected(product);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (_selectedProduct != null) ...[
                // ── Purchase Details ──
                Row(
                  children: [
                    // Quantity
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Quantity',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if ((double.tryParse(v) ?? 0) <= 0) return 'Must be > 0';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Purchase Unit
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _unitCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Purchase Unit',
                          hintText: 'e.g. kg, package',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => v?.isEmpty == true ? 'Required' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // ── Price ──
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceRielCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Unit Price (៛)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _priceDollarCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Unit Price (\$)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // ── Remark ──
                TextFormField(
                  controller: _remarkCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Remark (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),

                // ── C2S Section ──
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.primary.withValues(alpha: 0.08)
                        : AppTheme.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.swap_horiz_rounded, size: 18, color: AppTheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Convert to Stock (C2S)',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Parent C2S
                      TextFormField(
                        controller: _c2sQtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        decoration: InputDecoration(
                          labelText: '${_selectedProduct!.name} → stock tracking (${_selectedProduct!.unit})',
                          hintText: 'e.g. 10',
                          border: const OutlineInputBorder(),
                          suffixText: _selectedProduct!.unit,
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if ((double.tryParse(v) ?? 0) <= 0) return 'Must be > 0';
                          return null;
                        },
                      ),

                      // Sub-ingredient distributions
                      if (hasSubs) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Sub-ingredient distribution:',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...subs.map((sub) {
                          final ctrl = _subC2sControllers[sub.kitchenProductId]!;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TextFormField(
                              controller: ctrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                              ],
                              decoration: InputDecoration(
                                labelText: '↳ ${sub.name}',
                                border: const OutlineInputBorder(),
                                suffixText: sub.unit,
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ── Save Button ──
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.info,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(_saving ? 'Saving…' : 'Save Stock-In'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
