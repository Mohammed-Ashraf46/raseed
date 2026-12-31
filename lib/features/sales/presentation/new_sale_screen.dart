import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../data/models/app_models.dart';

class _SaleDraftLine {
  _SaleDraftLine({
    required this.product,
    required this.inputUnit,
    required this.availablePieces,
    required int initialUnitQty,
    required double initialUnitPrice,
  })  : qtyController = TextEditingController(text: initialUnitQty.toString()),
        priceController =
            TextEditingController(text: initialUnitPrice.toStringAsFixed(2));

  final Product product;
  String inputUnit; // 'piece' | 'carton'
  final int availablePieces;
  final TextEditingController qtyController;
  final TextEditingController priceController;

  int get unitQty {
    final parsed = int.tryParse(qtyController.text.trim()) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  double get enteredUnitPrice {
    final parsed = double.tryParse(priceController.text.trim()) ?? 0.0;
    return parsed < 0 ? 0.0 : parsed;
  }

  int get totalPieces =>
      inputUnit == 'carton' ? unitQty * product.piecesPerCarton : unitQty;

  double get piecePrice => inputUnit == 'carton'
      ? enteredUnitPrice / product.piecesPerCarton
      : enteredUnitPrice;

  double get lineTotal => unitQty * enteredUnitPrice;

  bool get exceedsAvailable => totalPieces > availablePieces;

  void setUnit(String newUnit) {
    if (inputUnit == newUnit) return;
    final pack = product.piecesPerCarton;
    final currentPrice = enteredUnitPrice;
    final currentQty = unitQty;

    if (newUnit == 'carton') {
      inputUnit = 'carton';
      qtyController.text =
          (currentQty <= 0 ? 1 : (currentQty >= pack ? currentQty ~/ pack : 1))
              .toString();
      priceController.text = (currentPrice * pack).toStringAsFixed(2);
    } else {
      inputUnit = 'piece';
      qtyController.text = (currentQty <= 0 ? 1 : currentQty * pack).toString();
      priceController.text = (currentPrice / pack).toStringAsFixed(2);
    }
  }

  void dispose() {
    qtyController.dispose();
    priceController.dispose();
  }
}

class NewSaleScreen extends ConsumerStatefulWidget {
  const NewSaleScreen({super.key, this.initialCustomerId});

  final String? initialCustomerId;

  @override
  ConsumerState<NewSaleScreen> createState() => _NewSaleScreenState();
}

class _NewSaleScreenState extends ConsumerState<NewSaleScreen> {
  final TextEditingController _invoiceNoController = TextEditingController();
  final TextEditingController _paidController =
      TextEditingController(text: '0');
  final TextEditingController _notesController = TextEditingController();

  String? _selectedCustomerId;
  String? _activeWarehouseId;
  String _activeWarehouseName = '';
  String _paymentMethod = 'cash';
  Map<String, int> _stockMap = {};
  final List<_SaleDraftLine> _lines = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedCustomerId = widget.initialCustomerId;
    _initSaleContext();
  }

  @override
  void dispose() {
    _invoiceNoController.dispose();
    _paidController.dispose();
    _notesController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _initSaleContext() async {
    final db = ref.read(appDatabaseProvider);
    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;

    final nextNo = await db.getNextSalesInvoiceNo();
    final warehouse = currentUser.role == UserRole.admin
        ? await db.getMainWarehouse()
        : await db.getRepWarehouse(currentUser.id);
    final customers = await db.getCustomerBalances();
    final map = warehouse == null
        ? <String, int>{}
        : await db.getWarehouseStockMap(warehouse.id);

    if (!mounted) return;
    setState(() {
      _invoiceNoController.text = nextNo;
      _activeWarehouseId = warehouse?.id;
      _activeWarehouseName = warehouse?.name ?? '';
      _stockMap = map;
      if (_selectedCustomerId == null && customers.isNotEmpty) {
        _selectedCustomerId = customers.first.id;
      }
    });
  }

  double get _grandTotal =>
      _lines.fold<double>(0.0, (sum, line) => sum + line.lineTotal);

  double get _paidAmount =>
      double.tryParse(_paidController.text.trim()) ?? 0.0;

  void _addOrIncrementProduct(
    Product product,
    String detectedUnit, {
    bool notify = true,
  }) {
    final avail = _stockMap[product.id] ?? 0;
    final pack = product.piecesPerCarton;
    final existingIdx = _lines.indexWhere((l) => l.product.id == product.id);

    setState(() {
      if (existingIdx != -1) {
        final existing = _lines[existingIdx];
        if (existing.inputUnit == detectedUnit) {
          existing.qtyController.text = (existing.unitQty + 1).toString();
        } else if (existing.inputUnit == 'carton' && detectedUnit == 'piece') {
          final nextPieces = existing.totalPieces + 1;
          final pPrice = existing.piecePrice;
          existing.inputUnit = 'piece';
          existing.qtyController.text = nextPieces.toString();
          existing.priceController.text = pPrice.toStringAsFixed(2);
        } else if (existing.inputUnit == 'piece' &&
            detectedUnit == 'carton' &&
            existing.unitQty % pack == 0) {
          final cartons = (existing.unitQty ~/ pack) + 1;
          final cPrice = existing.piecePrice * pack;
          existing.inputUnit = 'carton';
          existing.qtyController.text = cartons.toString();
          existing.priceController.text = cPrice.toStringAsFixed(2);
        } else {
          _lines.add(
            _SaleDraftLine(
              product: product,
              inputUnit: detectedUnit,
              availablePieces: avail,
              initialUnitQty: 1,
              initialUnitPrice: detectedUnit == 'carton'
                  ? product.sellPrice * pack
                  : product.sellPrice,
            ),
          );
        }
      } else {
        _lines.add(
          _SaleDraftLine(
            product: product,
            inputUnit: detectedUnit,
            availablePieces: avail,
            initialUnitQty: 1,
            initialUnitPrice: detectedUnit == 'carton'
                ? product.sellPrice * pack
                : product.sellPrice,
          ),
        );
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

  Future<void> _scanAndAdd() async {
    final code = await BarcodeScannerHelper.scan(
      context,
      title: 'مسح باركود للبيع',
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

  Future<void> _pickProduct() async {
    final products = await ref.read(productsWithStockProvider.future);
    if (!mounted) return;

    final availableProducts = products
        .where((item) => (_stockMap[item.product.id] ?? 0) > 0)
        .toList();

    final picked = await showAdaptiveModal<Product>(
      context: context,
      title: 'اختيار صنف متاح',
      builder: (modalContext) {
        if (availableProducts.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('لا توجد أصناف متوفرة في هذا المخزن حالياً.'),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: availableProducts.map((item) {
            final avail = _stockMap[item.product.id] ?? 0;
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(item.product.name),
              subtitle: Text(
                'المتاح: ${StockFormatter.format(avail, item.product.piecesPerCarton)} • السعر ${StockFormatter.formatCurrency(item.product.sellPrice)}',
              ),
              trailing: const Icon(Icons.add_circle_outline),
              onTap: () => Navigator.of(modalContext).pop(item.product),
            );
          }).toList(),
        );
      },
    );

    if (picked != null && mounted) {
      _addOrIncrementProduct(
        picked,
        picked.piecesPerCarton > 1 ? 'carton' : 'piece',
      );
    }
  }

  Future<void> _saveSale() async {
    if (_selectedCustomerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('اختر العميل أولاً.'),
        ),
      );
      return;
    }
    if (_activeWarehouseId == null) return;

    final validLines = _lines.where((l) => l.totalPieces > 0).toList();
    if (validLines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('أضف صنفاً واحداً على الأقل.'),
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
          ? await db.getNextSalesInvoiceNo()
          : _invoiceNoController.text.trim();

      await db.createSalesInvoice(
        invoiceNo: invoiceNo,
        customerId: _selectedCustomerId!,
        warehouseId: _activeWarehouseId!,
        createdBy: currentUser.id,
        paidAmount: _paidAmount,
        paymentMethod: _paymentMethod,
        notes: _notesController.text.trim(),
        items: validLines
            .map(
              (l) => NewSaleLineInput(
                productId: l.product.id,
                qtyPieces: l.totalPieces,
                unitPrice: l.piecePrice,
              ),
            )
            .toList(),
      );

      invalidateAllOperationalProviders(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ArgumentError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.danger,
            content: Text(e.message?.toString() ?? 'تحقق من الكميات المتاحة.'),
          ),
        );
      }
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
    final customersAsync = ref.watch(customerBalancesProvider);
    final theme = Theme.of(context);
    final customers = customersAsync.valueOrNull ?? const [];
    final remainingAfterPay =
        (_grandTotal - _paidAmount) > 0 ? (_grandTotal - _paidAmount) : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('فاتورة بيع وتسليم'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveSale,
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
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      if (_activeWarehouseName.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.warehouse_outlined,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'الصرف من: $_activeWarehouseName',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: _selectedCustomerId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'العميل *',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                                items: customers
                                    .map(
                                      (c) => DropdownMenuItem(
                                        value: c.id,
                                        child: Text(
                                          c.balanceDue > 0
                                              ? '${c.name} (عليه ${StockFormatter.formatCurrency(c.balanceDue)})'
                                              : c.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) =>
                                    setState(() => _selectedCustomerId = val),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _invoiceNoController,
                                      decoration: const InputDecoration(
                                        labelText: 'رقم الفاتورة',
                                        prefixIcon: Icon(Icons.receipt_outlined),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _notesController,
                                      decoration: const InputDecoration(
                                        labelText: 'ملاحظات',
                                        prefixIcon: Icon(Icons.notes_rounded),
                                      ),
                                    ),
                                  ),
                                ],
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
                              onPressed: _scanAndAdd,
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
                              onPressed: _pickProduct,
                              icon: const Icon(Icons.playlist_add_rounded),
                              label: const Text('اختيار صنف'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_lines.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.point_of_sale_rounded,
                                  size: 44,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'أضف الأصناف بالباركود أو من قائمة المتاح',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...List.generate(_lines.length, (index) {
                          final line = _lines[index];
                          final availText = StockFormatter.format(
                            line.availablePieces,
                            line.product.piecesPerCarton,
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                line.product.name,
                                                style:
                                                    theme.textTheme.titleMedium,
                                              ),
                                              Text(
                                                'المتاح: $availText (${line.availablePieces} قطعة)',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: line.exceedsAvailable
                                                      ? AppColors.danger
                                                      : AppColors.primary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () {
                                            setState(() {
                                              _lines.removeAt(index).dispose();
                                            });
                                          },
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: AppColors.danger,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    SegmentedButton<String>(
                                      segments: const [
                                        ButtonSegment(
                                          value: 'piece',
                                          label: Text('قطعة'),
                                        ),
                                        ButtonSegment(
                                          value: 'carton',
                                          label: Text('كرتونة'),
                                        ),
                                      ],
                                      selected: {line.inputUnit},
                                      onSelectionChanged: (sel) {
                                        setState(() => line.setUnit(sel.first));
                                      },
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: line.qtyController,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              FilteringTextInputFormatter
                                                  .digitsOnly,
                                            ],
                                            onChanged: (_) => setState(() {}),
                                            decoration: InputDecoration(
                                              labelText:
                                                  line.inputUnit == 'carton'
                                                      ? 'الكراتين'
                                                      : 'القطع',
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextField(
                                            controller: line.priceController,
                                            keyboardType:
                                                const TextInputType
                                                    .numberWithOptions(
                                              decimal: true,
                                            ),
                                            onChanged: (_) => setState(() {}),
                                            decoration: InputDecoration(
                                              labelText:
                                                  line.inputUnit == 'carton'
                                                      ? 'سعر الكرتونة'
                                                      : 'سعر القطعة',
                                              suffixText: 'ج.م',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${line.totalPieces} قطعة',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        Text(
                                          StockFormatter.formatCurrency(
                                            line.lineTotal,
                                          ),
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'التحصيل الفوري (المدفوع الآن)',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _paidController,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        labelText: 'المدفوع الآن',
                                        suffixText: 'ج.م',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  OutlinedButton(
                                    onPressed: () {
                                      setState(() {
                                        _paidController.text =
                                            _grandTotal.toStringAsFixed(2);
                                      });
                                    },
                                    child: const Text('سداد كامل'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SegmentedButton<String>(
                                segments: const [
                                  ButtonSegment(
                                    value: 'cash',
                                    label: Text('كاش'),
                                  ),
                                  ButtonSegment(
                                    value: 'transfer',
                                    label: Text('تحويل'),
                                  ),
                                  ButtonSegment(
                                    value: 'wallet',
                                    label: Text('محفظة'),
                                  ),
                                ],
                                selected: {_paymentMethod},
                                onSelectionChanged: (sel) {
                                  setState(
                                    () => _paymentMethod = sel.first,
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'المتبقي آجل على العميل:',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  Text(
                                    StockFormatter.formatCurrency(
                                      remainingAfterPay,
                                    ),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: remainingAfterPay > 0
                                          ? AppColors.accent
                                          : AppColors.success,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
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
                              'إجمالي الفاتورة',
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
                        onPressed: _isSaving ? null : _saveSale,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('تسليم واعتماد'),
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
