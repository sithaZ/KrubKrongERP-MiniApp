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

  void _openEditSheet(
      BuildContext context, KitchenStockIn entry, List<KitchenDailyRow> allIngredients) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditStockInSheet(
        entry: entry,
        allIngredients: allIngredients,
        date: widget.date,
      ),
    );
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
                          _cell('Qty', 60, borderColor, theme, isHeader: true),
                          _cell('Total Price\n(៛)', 100, borderColor, theme, isHeader: true),
                          _cell('Total Price\n(\$)', 100, borderColor, theme, isHeader: true),
                          _cell('C2S', 120, borderColor, theme, isHeader: true),
                          _cell('Remark', 120, borderColor, theme, isHeader: true),
                          if (widget.canManage)
                            _cell('', 75, borderColor, theme, isHeader: true),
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

                      final isConverted = e.c2sQuantity > 0 || e.subDistributions.any((s) => s.quantity > 0);
                      final c2sText = e.subDistributions.isNotEmpty
                          ? e.subDistributions
                              .map((s) => '${s.name}: ${_fmt(s.quantity)} ${s.unit}')
                              .join(', ')
                          : '${_fmt(e.c2sQuantity)} ${e.c2sUnit}';

                      final displayC2s = !isConverted
                          ? 'Not Converted\n(In Bulk)'
                          : ((e.c2sDate.isNotEmpty && e.c2sDate != e.date)
                              ? '$c2sText\n(${e.c2sDate})'
                              : c2sText);

                      return Container(
                        color: rowBg,
                        child: Row(
                          children: [
                            _cell('${i + 1}', 40, borderColor, theme),
                            _cell(e.categoryName, 100, borderColor, theme),
                            _cell(e.productName, 150, borderColor, theme, bold: true),
                            _cell(e.stockInUnit, 60, borderColor, theme, align: TextAlign.center),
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
                            _cell(displayC2s, 120, borderColor, theme,
                              color: isConverted ? AppTheme.primary : AppTheme.warning,
                            ),
                            _cell(e.remark.isEmpty ? '-' : e.remark, 120, borderColor, theme),
                            if (widget.canManage)
                              Container(
                                width: 75,
                                height: 44,
                                decoration: BoxDecoration(
                                  border: Border(right: BorderSide(color: borderColor)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_calendar_rounded, size: 16, color: AppTheme.primary),
                                      tooltip: 'Edit / Convert',
                                      onPressed: () => _openEditSheet(context, e, ref.read(kitchenSheetProvider).rows),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppTheme.error),
                                      onPressed: () => _confirmDelete(e),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                  ],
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
  late String _c2sDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _c2sDate = widget.date;
  }

  Future<void> _selectC2sDate() async {
    final current = DateTime.tryParse(_c2sDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _c2sDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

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

      final totalRiel = double.tryParse(_priceRielCtrl.text) ?? 0;
      final totalDollar = double.tryParse(_priceDollarCtrl.text) ?? 0;
      final qty = double.tryParse(_qtyCtrl.text) ?? 0;

      final unitRiel = qty > 0 ? totalRiel / qty : 0.0;
      final unitDollar = qty > 0 ? totalDollar / qty : 0.0;

      await ref.read(kitchenStockInProvider.notifier).createStockIn(
            kitchenProductId: _selectedProduct!.kitchenProductId,
            date: widget.date,
            stockInUnit: _unitCtrl.text.trim(),
            quantity: qty,
            c2sQuantity: double.tryParse(_c2sQtyCtrl.text) ?? 0,
            c2sUnit: _selectedProduct!.unit,
            c2sDate: _c2sDate,
            unitPriceRiel: unitRiel,
            unitPriceDollar: unitDollar,
            totalPriceRiel: totalRiel,
            totalPriceDollar: totalDollar,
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
                          labelText: 'Total Price (៛)',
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
                          labelText: 'Total Price (\$)',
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

                      // C2S Date Selector
                      InkWell(
                        onTap: _selectC2sDate,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.calendar_today_rounded,
                                      size: 16, color: AppTheme.primary),
                                  const SizedBox(width: 8),
                                  Text(
                                    'C2S Date: $_c2sDate',
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              const Text(
                                'Change Date',
                                style: TextStyle(
                                  color: AppTheme.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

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
                          if (hasSubs) return null;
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

class _EditStockInSheet extends ConsumerStatefulWidget {
  const _EditStockInSheet({
    required this.entry,
    required this.allIngredients,
    required this.date,
  });

  final KitchenStockIn entry;
  final List<KitchenDailyRow> allIngredients;
  final String date;

  @override
  ConsumerState<_EditStockInSheet> createState() => _EditStockInSheetState();
}

class _EditStockInSheetState extends ConsumerState<_EditStockInSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _qtyCtrl;
  late TextEditingController _unitCtrl;
  late TextEditingController _priceRielCtrl;
  late TextEditingController _priceDollarCtrl;
  late TextEditingController _remarkCtrl;
  late TextEditingController _c2sQtyCtrl;
  late String _c2sDate;
  bool _saving = false;

  final Map<String, TextEditingController> _subC2sControllers = {};

  List<KitchenDailyRow> get _subIngredients {
    return widget.allIngredients
        .where((r) => r.isSubProduct && r.parentId == widget.entry.kitchenProductId)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(text: widget.entry.quantity.toString());
    _unitCtrl = TextEditingController(text: widget.entry.stockInUnit);
    _priceRielCtrl = TextEditingController(text: widget.entry.totalPriceRiel.toString());
    _priceDollarCtrl = TextEditingController(text: widget.entry.totalPriceDollar.toString());
    _remarkCtrl = TextEditingController(text: widget.entry.remark);
    _c2sQtyCtrl = TextEditingController(text: widget.entry.c2sQuantity > 0 ? widget.entry.c2sQuantity.toString() : '');
    _c2sDate = widget.entry.c2sDate.isNotEmpty ? widget.entry.c2sDate : widget.date;

    for (final sub in _subIngredients) {
      final existingSub = widget.entry.subDistributions
          .firstWhere((s) => s.kitchenProductId == sub.kitchenProductId,
              orElse: () => SubDistribution(kitchenProductId: '', name: '', quantity: 0, unit: ''));
      _subC2sControllers[sub.kitchenProductId] = TextEditingController(
        text: existingSub.quantity > 0 ? existingSub.quantity.toString() : '',
      );
    }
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

  Future<void> _selectC2sDate() async {
    final current = DateTime.tryParse(_c2sDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _c2sDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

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

      final totalRiel = double.tryParse(_priceRielCtrl.text) ?? 0;
      final totalDollar = double.tryParse(_priceDollarCtrl.text) ?? 0;
      final qty = double.tryParse(_qtyCtrl.text) ?? 0;

      await ref.read(kitchenStockInProvider.notifier).updateStockIn(
            id: widget.entry.id,
            quantity: qty,
            stockInUnit: _unitCtrl.text.trim(),
            c2sQuantity: double.tryParse(_c2sQtyCtrl.text) ?? 0,
            c2sUnit: widget.entry.c2sUnit,
            c2sDate: _c2sDate,
            totalPriceRiel: totalRiel,
            totalPriceDollar: totalDollar,
            remark: _remarkCtrl.text.trim(),
            subDistributions: subDistributions,
          );

      // Refresh daily sheet on both purchase date and C2S date
      await ref.read(kitchenSheetProvider.notifier).loadSheet(widget.date);
      if (_c2sDate != widget.date) {
        await ref.read(kitchenSheetProvider.notifier).loadSheet(_c2sDate);
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text('Stock-in updated & converted!', style: TextStyle(color: Colors.white)),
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
                'Edit / Convert Stock-In',
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Update details or set C2S date to convert this stock to sale.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${widget.entry.productName} (${widget.entry.categoryName})',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 16),

              // Quantity & Unit
              Row(
                children: [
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
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _unitCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Purchase Unit',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => v?.isEmpty == true ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Total Prices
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
                        labelText: 'Total Price (៛)',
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
                        labelText: 'Total Price (\$)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Remark
              TextFormField(
                controller: _remarkCtrl,
                decoration: const InputDecoration(
                  labelText: 'Remark (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              // ── C2S Conversion Section ──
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

                    // C2S Date Selector
                    InkWell(
                      onTap: _selectC2sDate,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.calendar_today_rounded,
                                    size: 16, color: AppTheme.primary),
                                const SizedBox(width: 8),
                                Text(
                                  'C2S Date: $_c2sDate',
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const Text(
                              'Change Date',
                              style: TextStyle(
                                color: AppTheme.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Parent C2S
                    TextFormField(
                      controller: _c2sQtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                      ],
                      decoration: InputDecoration(
                        labelText: '${widget.entry.productName} → stock tracking (${widget.entry.c2sUnit})',
                        hintText: 'Enter quantity to convert to sale',
                        border: const OutlineInputBorder(),
                        suffixText: widget.entry.c2sUnit,
                      ),
                    ),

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

              // Save Button
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(_saving ? 'Updating…' : 'Update & Convert Stock'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
