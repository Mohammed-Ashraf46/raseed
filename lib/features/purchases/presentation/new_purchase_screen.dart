import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../data/models/app_models.dart';

class _PurchaseDraftLine {
  _PurchaseDraftLine({
    required this.product,
    required this.inputUnit,
    required int initialUnitQty,
    required double initialUnitCost,
  })  : qtyController = TextEditingController(text: initialUnitQty.toString()),
        costController =
            TextEditingController(text: initialUnitCost.toStringAsFixed(2));

  final Product product;
  String inputUnit; // 'piece' | 'carton'
  final TextEditingController qtyController;
  final TextEditingController costController;

  int get unitQty {
    final parsed = int.tryParse(qtyController.text.trim()) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  double get enteredUnitCost {
    final parsed = double.tryParse(costController.text.trim()) ?? 0.0;
    return parsed < 0 ? 0.0 : parsed;
  }

  int get totalPieces {
    if (inputUnit == 'carton') {
      return unitQty * product.piecesPerCarton;
    }
    return unitQty;
  }

  double get pieceCost {
    if (inputUnit == 'carton') {
      return enteredUnitCost / product.piecesPerCarton;
    }
    return enteredUnitCost;
  }

  double get lineSubtotal => unitQty * enteredUnitCost;

  void setUnit(String newUnit) {
    if (inputUnit == newUnit) return;
    final pack = product.piecesPerCarton;
    final currentCost = enteredUnitCost;
    final currentQty = unitQty;

    if (newUnit == 'carton') {
      final newCost = currentCost * pack;
      final newQty = currentQty <= 0
          ? 1
          : (currentQty >= pack ? currentQty ~/ pack : 1);
      inputUnit = 'carton';
      qtyController.text = newQty.toString();
      costController.text = newCost.toStringAsFixed(2);
    } else {
      final newCost = currentCost / pack;
      final newQty = currentQty <= 0 ? 1 : currentQty * pack;
      inputUnit = 'piece';
      qtyController.text = newQty.toString();
      costController.text = newCost.toStringAsFixed(2);
    }
  }

  void dispose() {
    qtyController.dispose();
    costController.dispose();
  }
}

class NewPurchaseScreen extends ConsumerStatefulWidget {
  const NewPurchaseScreen({
    super.key,
    this.initialProduct,
    this.initialIsCarton = false,
  });

  final Product? initialProduct;
  final bool initialIsCarton;

  @override
  ConsumerState<NewPurchaseScreen> createState() => _NewPurchaseScreenState();
}

class _NewPurchaseScreenState extends ConsumerState<NewPurchaseScreen> {
  final TextEditingController _invoiceNoController = TextEditingController();
  final TextEditingController _supplierController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  final List<_PurchaseDraftLine> _lines = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadNextInvoiceNo();
    if (widget.initialProduct != null) {
      _addOrIncrementProduct(
        widget.initialProduct!,
        widget.initialIsCarton ? 'carton' : 'piece',
        notify: false,
      );
    }
  }

  @override
  void dispose() {
    _invoiceNoController.dispose();
    _supplierController.dispose();
    _notesController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _loadNextInvoiceNo() async {
    final db = ref.read(appDatabaseProvider);
    final nextNo = await db.getNextPurchaseInvoiceNo();
    if (mounted && _invoiceNoController.text.isEmpty) {
      _invoiceNoController.text = nextNo;
    }
  }

  double get _grandTotal {
    return _lines.fold<double>(0.0, (sum, line) => sum + line.lineSubtotal);
  }

  int get _totalPieces {
    return _lines.fold<int>(0, (sum, line) => sum + line.totalPieces);
  }

  void _addOrIncrementProduct(
    Product product,
    String detectedUnit, {
    bool notify = true,
  }) {
    final pack = product.piecesPerCarton;
    final exactIndex = _lines.indexWhere(
      (l) => l.product.id == product.id && l.inputUnit == detectedUnit,
    );

    setState(() {
      if (exactIndex != -1) {
        final existing = _lines[exactIndex];
        existing.qtyController.text = (existing.unitQty + 1).toString();
      } else {
        final sameProdIndex =
            _lines.indexWhere((l) => l.product.id == product.id);
        if (sameProdIndex != -1) {
          final existing = _lines[sameProdIndex];
          if (existing.inputUnit == 'carton' && detectedUnit == 'piece') {
            final total = existing.totalPieces + 1;
            final pieceCost = existing.pieceCost;
            existing.inputUnit = 'piece';
            existing.qtyController.text = total.toString();
            existing.costController.text = pieceCost.toStringAsFixed(2);
          } else if (existing.inputUnit == 'piece' &&
              detectedUnit == 'carton' &&
              existing.unitQty % pack == 0) {
            final cartons = (existing.unitQty ~/ pack) + 1;
            final cartonCost = existing.pieceCost * pack;
            existing.inputUnit = 'carton';
            existing.qtyController.text = cartons.toString();
            existing.costController.text = cartonCost.toStringAsFixed(2);
          } else {
            _lines.add(
              _PurchaseDraftLine(
                product: product,
                inputUnit: detectedUnit,
                initialUnitQty: 1,
                initialUnitCost: detectedUnit == 'carton'
                    ? product.buyPrice * pack
                    : product.buyPrice,
              ),
            );
          }
        } else {
          _lines.add(
            _PurchaseDraftLine(
              product: product,
              inputUnit: detectedUnit,
              initialUnitQty: 1,
              initialUnitCost: detectedUnit == 'carton'
                  ? product.buyPrice * pack
                  : product.buyPrice,
            ),
          );
        }
      }
    });

    if (notify && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          content: Text(
            'تمت إضافة "${product.name}" (${detectedUnit == 'carton' ? 'كرتونة' : 'قطعة'})',
          ),
        ),
      );
    }
  }

  Future<void> _scanBarcodeAndAdd() async {
    final code = await BarcodeScannerHelper.scan(
      context,
      title: 'مسح باركود للمشتريات',
    );
    if (code == null || !mounted) return;

    final db = ref.read(appDatabaseProvider);
    final result = await db.findProductByBarcodeOrCode(code);
    if (!mounted) return;

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('لم يتم العثور على صنف بالباركود "$code".'),
        ),
      );
      return;
    }

    _addOrIncrementProduct(
      result.details.product,
      result.isCartonBarcode ? 'carton' : 'piece',
    );
  }

  Future<void> _pickProductManually() async {
    final products = await ref.read(productsWithStockProvider.future);
    if (!mounted) return;

    final picked = await showAdaptiveModal<Product>(
      context: context,
      title: 'اختيار صنف',
      builder: (modalContext) => _ProductPickerList(products: products),
    );
    if (picked != null && mounted) {
      _addOrIncrementProduct(picked, 'carton');
    }
  }

  Future<void> _saveInvoice() async {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('أضف صنفاً واحداً على الأقل قبل الحفظ.'),
        ),
      );
      return;
    }

    final validLines = _lines.where((l) => l.totalPieces > 0).toList();
    if (validLines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('الكميات يجب أن تكون أكبر من صفر.'),
        ),
      );
      return;
    }

    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;

    setState(() => _isSaving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final invoiceNo = _invoiceNoController.text.trim().isEmpty
          ? await db.getNextPurchaseInvoiceNo()
          : _invoiceNoController.text.trim();

      await db.createPurchaseInvoice(
        invoiceNo: invoiceNo,
        supplierName: _supplierController.text.trim(),
        createdBy: currentUser.id,
        notes: _notesController.text.trim(),
        items: validLines
            .map(
              (l) => NewPurchaseLineInput(
                productId: l.product.id,
                qtyPieces: l.totalPieces,
                unitCost: l.pieceCost,
                inputUnit: l.inputUnit,
              ),
            )
            .toList(),
      );

      ref.invalidate(purchaseInvoicesProvider);
      ref.invalidate(productsWithStockProvider);
      ref.invalidate(dashboardSummaryProvider);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('تعذر حفظ الفاتورة: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('فاتورة مشتريات جديدة'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveInvoice,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: const Text('حفظ الفاتورة'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  if (constraints.maxWidth >= 540) {
                                    return Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _invoiceNoController,
                                            decoration: const InputDecoration(
                                              labelText: 'رقم الفاتورة',
                                              prefixIcon:
                                                  Icon(Icons.receipt_outlined),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          flex: 2,
                                          child: TextField(
                                            controller: _supplierController,
                                            decoration: const InputDecoration(
                                              labelText: 'اسم المورد',
                                              hintText: 'مثال: شركة النيل',
                                              prefixIcon: Icon(
                                                Icons.storefront_outlined,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  }
                                  return Column(
                                    children: [
                                      TextField(
                                        controller: _invoiceNoController,
                                        decoration: const InputDecoration(
                                          labelText: 'رقم الفاتورة',
                                          prefixIcon:
                                              Icon(Icons.receipt_outlined),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _supplierController,
                                        decoration: const InputDecoration(
                                          labelText: 'اسم المورد',
                                          hintText: 'مثال: شركة النيل',
                                          prefixIcon:
                                              Icon(Icons.storefront_outlined),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _notesController,
                                decoration: const InputDecoration(
                                  labelText: 'ملاحظات (اختياري)',
                                  prefixIcon: Icon(Icons.notes_rounded),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _scanBarcodeAndAdd,
                              icon: const Icon(Icons.qr_code_scanner_rounded),
                              label: const Text('مسح باركود'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickProductManually,
                              icon: const Icon(Icons.playlist_add_rounded),
                              label: const Text('اختيار صنف'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_lines.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.add_shopping_cart_rounded,
                                  size: 44,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'امسح باركود الصنف أو اختر من القائمة',
                                  style: theme.textTheme.titleMedium,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'مسح باركود الكرتونة يحدد الوحدة تلقائياً كـ "كرتونة"، ومسح باركود القطعة يحددها كـ "قطعة".',
                                  style: theme.textTheme.bodySmall,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...List.generate(_lines.length, (index) {
                          final line = _lines[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _PurchaseLineCard(
                              line: line,
                              onChanged: () => setState(() {}),
                              onUnitChanged: (newUnit) {
                                setState(() => line.setUnit(newUnit));
                              },
                              onRemove: () {
                                setState(() {
                                  final removed = _lines.removeAt(index);
                                  removed.dispose();
                                });
                              },
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color,
                    border: Border(
                      top: BorderSide(color: theme.dividerColor),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'الإجمالي (${_lines.length} بنود • ${StockFormatter.formatCount(_totalPieces)} قطعة)',
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              StockFormatter.formatCurrency(_grandTotal),
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _saveInvoice,
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('تأكيد وتوريد'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PurchaseLineCard extends StatelessWidget {
  const _PurchaseLineCard({
    required this.line,
    required this.onChanged,
    required this.onUnitChanged,
    required this.onRemove,
  });

  final _PurchaseDraftLine line;
  final VoidCallback onChanged;
  final ValueChanged<String> onUnitChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCarton = line.inputUnit == 'carton';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.product.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        '${line.product.code} • الكرتونة = ${line.product.piecesPerCarton} قطعة',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'حذف البند',
                  onPressed: onRemove,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'piece', label: Text('قطعة')),
                ButtonSegment(value: 'carton', label: Text('كرتونة')),
              ],
              selected: {line.inputUnit},
              onSelectionChanged: (selection) {
                onUnitChanged(selection.first);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: line.qtyController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      labelText: isCarton ? 'عدد الكراتين' : 'عدد القطع',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: line.costController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      labelText: isCarton ? 'سعر الكرتونة' : 'سعر القطعة',
                      suffixText: 'ج.م',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'الإجمالي بالمخزن: ${StockFormatter.formatCount(line.totalPieces)} قطعة (${StockFormatter.formatCurrency(line.pieceCost)} / قطعة)',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  StockFormatter.formatCurrency(line.lineSubtotal),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductPickerList extends StatefulWidget {
  const _ProductPickerList({required this.products});

  final List<ProductWithStock> products;

  @override
  State<_ProductPickerList> createState() => _ProductPickerListState();
}

class _ProductPickerListState extends State<_ProductPickerList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.products.where((item) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return item.product.name.toLowerCase().contains(q) ||
          item.product.code.toLowerCase().contains(q) ||
          (item.product.unitBarcode?.contains(q) ?? false) ||
          (item.product.cartonBarcode?.contains(q) ?? false);
    }).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          autofocus: true,
          onChanged: (val) => setState(() => _query = val.trim()),
          decoration: const InputDecoration(
            labelText: 'بحث عن صنف بالاسم أو الكود',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('لا توجد أصناف مطابقة.'),
          )
        else
          ...filtered.map(
            (item) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(item.product.name),
              subtitle: Text(
                '${item.product.code} • الرصيد: ${StockFormatter.format(item.mainStockPieces, item.product.piecesPerCarton)}',
              ),
              trailing: Text(
                StockFormatter.formatCurrency(item.product.buyPrice),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onTap: () => Navigator.of(context).pop(item.product),
            ),
          ),
      ],
    );
  }
}
