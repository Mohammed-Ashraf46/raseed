import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../data/models/app_models.dart';

Future<void> showQuickStockAuditModal(BuildContext context) {
  return showAdaptiveModal<void>(
    context: context,
    title: 'جرد سريع بالكاميرا',
    builder: (_) => const _QuickStockAuditBody(),
  );
}

class _QuickStockAuditBody extends ConsumerStatefulWidget {
  const _QuickStockAuditBody();

  @override
  ConsumerState<_QuickStockAuditBody> createState() =>
      _QuickStockAuditBodyState();
}

class _QuickStockAuditBodyState extends ConsumerState<_QuickStockAuditBody> {
  final TextEditingController _cartonsController = TextEditingController();
  final TextEditingController _piecesController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  ProductWithStock? _selected;
  bool _isSaving = false;
  String? _statusMessage;

  @override
  void dispose() {
    _cartonsController.dispose();
    _piecesController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _selectProduct(ProductWithStock item) {
    final pack = item.product.piecesPerCarton;
    final cartons = pack > 1 ? item.mainStockPieces ~/ pack : 0;
    final pieces = pack > 1 ? item.mainStockPieces % pack : item.mainStockPieces;

    setState(() {
      _selected = item;
      _cartonsController.text = cartons.toString();
      _piecesController.text = pieces.toString();
      _statusMessage = null;
    });
  }

  int get _actualTotalPieces {
    final selected = _selected;
    if (selected == null) return 0;
    final pack = selected.product.piecesPerCarton;
    final cartons = int.tryParse(_cartonsController.text.trim()) ?? 0;
    final pieces = int.tryParse(_piecesController.text.trim()) ?? 0;
    return (pack > 1 ? cartons * pack : 0) + pieces;
  }

  Future<void> _scanProduct() async {
    final code = await BarcodeScannerHelper.scan(
      context,
      title: 'مسح باركود الصنف للجرد',
    );
    if (code == null || !mounted) return;

    final db = ref.read(appDatabaseProvider);
    final result = await db.findProductByBarcodeOrCode(code);
    if (!mounted) return;

    if (result == null) {
      setState(() {
        _statusMessage = 'لم يتم العثور على صنف بالباركود "$code".';
      });
      return;
    }
    _selectProduct(result.details);
  }

  Future<void> _applyAdjustment() async {
    final selected = _selected;
    if (selected == null) return;

    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;

    setState(() => _isSaving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final delta = await db.applyStockAdjustment(
        productId: selected.product.id,
        actualMainPieces: _actualTotalPieces,
        createdBy: currentUser.id,
        notes: _notesController.text.trim(),
      );

      ref.invalidate(productsWithStockProvider);
      ref.invalidate(dashboardSummaryProvider);

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            delta == 0
                ? 'الرصيد مطابق للنظام (${selected.product.name}).'
                : 'تمت تسوية الجرد للصنف "${selected.product.name}" (الفرق: ${delta > 0 ? '+' : ''}$delta قطعة).',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final productsAsync = ref.watch(productsWithStockProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _scanProduct,
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('مسح باركود الصنف'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
        ),
        const SizedBox(height: 12),
        productsAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('تعذر تحميل الأصناف: $e'),
          data: (products) => DropdownButtonFormField<String>(
            initialValue: _selected?.product.id,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'أو اختر الصنف يدوياً',
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
            items: products
                .map(
                  (item) => DropdownMenuItem<String>(
                    value: item.product.id,
                    child: Text(
                      '${item.product.name} (${item.product.code})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (id) {
              if (id == null) return;
              final match = products.firstWhere((e) => e.product.id == id);
              _selectProduct(match);
            },
          ),
        ),
        if (_statusMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            _statusMessage!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (_selected != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'رصيد النظام الحالي (المخزن الرئيسي):',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '${StockFormatter.format(_selected!.mainStockPieces, _selected!.product.piecesPerCarton)} (${_selected!.mainStockPieces} قطعة)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (_selected!.product.piecesPerCarton > 1) ...[
                Expanded(
                  child: TextField(
                    controller: _cartonsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText:
                          'الكراتين (${_selected!.product.piecesPerCarton} ق)',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: _piecesController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'القطع الفردية',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final diff = _actualTotalPieces - _selected!.mainStockPieces;
              final diffColor = diff == 0
                  ? AppColors.success
                  : diff > 0
                      ? AppColors.info
                      : AppColors.danger;
              final diffText = diff == 0
                  ? 'مطابق تماماً'
                  : 'الفرق: ${diff > 0 ? '+' : ''}${StockFormatter.format(diff, _selected!.product.piecesPerCarton)} (${diff > 0 ? '+' : ''}$diff قطعة)';

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: diffColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'الفعلي: $_actualTotalPieces قطعة',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        diffText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: diffColor,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            decoration: const InputDecoration(
              labelText: 'ملاحظات التسوية (اختياري)',
              hintText: 'مثال: جرد دوري / تالف',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('إلغاء'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _applyAdjustment,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.fact_check_rounded),
                  label: const Text('اعتماد التسوية'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
