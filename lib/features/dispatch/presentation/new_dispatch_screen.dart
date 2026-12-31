import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../data/models/app_models.dart';

class _DispatchDraftLine {
  _DispatchDraftLine({
    required this.product,
    required this.inputUnit,
    required this.availablePieces,
    required int initialUnitQty,
  }) : qtyController = TextEditingController(text: initialUnitQty.toString());

  final Product product;
  String inputUnit; // 'piece' | 'carton'
  final int availablePieces;
  final TextEditingController qtyController;

  int get unitQty {
    final parsed = int.tryParse(qtyController.text.trim()) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  int get totalPieces =>
      inputUnit == 'carton' ? unitQty * product.piecesPerCarton : unitQty;

  bool get exceedsAvailable => totalPieces > availablePieces;

  void setUnit(String newUnit) {
    if (inputUnit == newUnit) return;
    final pack = product.piecesPerCarton;
    final currentQty = unitQty;
    if (newUnit == 'carton') {
      final newQty = currentQty <= 0
          ? 1
          : (currentQty >= pack ? currentQty ~/ pack : 1);
      inputUnit = 'carton';
      qtyController.text = newQty.toString();
    } else {
      final newQty = currentQty <= 0 ? 1 : currentQty * pack;
      inputUnit = 'piece';
      qtyController.text = newQty.toString();
    }
  }

  void dispose() => qtyController.dispose();
}

class NewDispatchScreen extends ConsumerStatefulWidget {
  const NewDispatchScreen({
    super.key,
    this.initialRepUserId,
    this.isReturn = false,
    this.initialProduct,
    this.initialIsCarton = false,
  });

  final String? initialRepUserId;
  final bool isReturn;
  final Product? initialProduct;
  final bool initialIsCarton;

  @override
  ConsumerState<NewDispatchScreen> createState() => _NewDispatchScreenState();
}

class _NewDispatchScreenState extends ConsumerState<NewDispatchScreen> {
  final TextEditingController _voucherNoController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String? _selectedRepId;
  Map<String, int> _availableStockMap = {};
  final List<_DispatchDraftLine> _lines = [];
  bool _isSaving = false;
  bool _loadingStock = false;

  @override
  void initState() {
    super.initState();
    _selectedRepId = widget.initialRepUserId;
    _initDefaults();
  }

  @override
  void dispose() {
    _voucherNoController.dispose();
    _notesController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _initDefaults() async {
    final db = ref.read(appDatabaseProvider);
    final nextNo = await db.getNextDispatchVoucherNo(
      voucherType: widget.isReturn ? 'return' : 'dispatch',
    );
    final users = await db.getUsers();
    final reps = users.where((u) => u.role == UserRole.rep).toList();

    if (!mounted) return;
    _voucherNoController.text = nextNo;
    if (_selectedRepId == null && reps.isNotEmpty) {
      _selectedRepId = reps.first.id;
    }

    await _refreshAvailableStock();

    if (widget.initialProduct != null && mounted) {
      _addOrIncrementProduct(
        widget.initialProduct!,
        widget.initialIsCarton ? 'carton' : 'piece',
        notify: false,
      );
    }
  }

  Future<void> _refreshAvailableStock() async {
    setState(() => _loadingStock = true);
    try {
      final db = ref.read(appDatabaseProvider);
      Warehouse? targetWarehouse;
      if (widget.isReturn) {
        if (_selectedRepId != null) {
          targetWarehouse = await db.getRepWarehouse(_selectedRepId!);
        }
      } else {
        targetWarehouse = await db.getMainWarehouse();
      }
      final map = targetWarehouse == null
          ? <String, int>{}
          : await db.getWarehouseStockMap(targetWarehouse.id);

      if (mounted) {
        setState(() => _availableStockMap = map);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingStock = false);
      }
    }
  }

  void _addOrIncrementProduct(
    Product product,
    String detectedUnit, {
    bool notify = true,
  }) {
    final available = _availableStockMap[product.id] ?? 0;
    final pack = product.piecesPerCarton;

    final existingIdx = _lines.indexWhere((l) => l.product.id == product.id);
    setState(() {
      if (existingIdx != -1) {
        final existing = _lines[existingIdx];
        if (existing.inputUnit == detectedUnit) {
          existing.qtyController.text = (existing.unitQty + 1).toString();
        } else if (existing.inputUnit == 'carton' && detectedUnit == 'piece') {
          final nextPieces = existing.totalPieces + 1;
          existing.inputUnit = 'piece';
          existing.qtyController.text = nextPieces.toString();
        } else if (existing.inputUnit == 'piece' &&
            detectedUnit == 'carton' &&
            existing.unitQty % pack == 0) {
          existing.inputUnit = 'carton';
          existing.qtyController.text =
              ((existing.unitQty ~/ pack) + 1).toString();
        } else {
          _lines.add(
            _DispatchDraftLine(
              product: product,
              inputUnit: detectedUnit,
              availablePieces: available,
              initialUnitQty: 1,
            ),
          );
        }
      } else {
        _lines.add(
          _DispatchDraftLine(
            product: product,
            inputUnit: detectedUnit,
            availablePieces: available,
            initialUnitQty: 1,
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

  Future<void> _loadAllRemainingRepStock() async {
    if (_selectedRepId == null) return;
    final db = ref.read(appDatabaseProvider);
    final repItems = await db.getRepCustodyStock(_selectedRepId!);
    if (!mounted) return;

    if (repItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('لا توجد أصناف متبقية في عهدة هذا المندوب.'),
        ),
      );
      return;
    }

    setState(() {
      for (final line in _lines) {
        line.dispose();
      }
      _lines.clear();
      for (final item in repItems) {
        _lines.add(
          _DispatchDraftLine(
            product: item.product,
            inputUnit: 'piece',
            availablePieces: item.quantityPieces,
            initialUnitQty: item.quantityPieces,
          ),
        );
      }
    });
  }

  Future<void> _scanBarcodeAndAdd() async {
    final code = await BarcodeScannerHelper.scan(
      context,
      title: widget.isReturn
          ? 'مسح باركود للمرتجع'
          : 'مسح باركود للصرف',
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
      builder: (modalContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: products.map((item) {
          final avail = _availableStockMap[item.product.id] ?? 0;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: Text(item.product.name),
            subtitle: Text(
              'المتاح: ${StockFormatter.format(avail, item.product.piecesPerCarton)} ($avail قطعة)',
            ),
            trailing: Icon(
              avail > 0 ? Icons.add_circle_outline : Icons.block_outlined,
              color: avail > 0 ? AppColors.primary : AppColors.danger,
            ),
            onTap: () => Navigator.of(modalContext).pop(item.product),
          );
        }).toList(),
      ),
    );

    if (picked != null && mounted) {
      _addOrIncrementProduct(
        picked,
        picked.piecesPerCarton > 1 ? 'carton' : 'piece',
      );
    }
  }

  Future<void> _saveVoucher() async {
    if (_selectedRepId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('اختر المندوب أولاً.'),
        ),
      );
      return;
    }

    final validLines = _lines.where((l) => l.totalPieces > 0).toList();
    if (validLines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('أضف صنفاً واحداً بكمية أكبر من صفر.'),
        ),
      );
      return;
    }

    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;

    setState(() => _isSaving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final voucherNo = _voucherNoController.text.trim().isEmpty
          ? await db.getNextDispatchVoucherNo(
              voucherType: widget.isReturn ? 'return' : 'dispatch',
            )
          : _voucherNoController.text.trim();

      final inputs = validLines
          .map(
            (l) => NewDispatchLineInput(
              productId: l.product.id,
              qtyPieces: l.totalPieces,
            ),
          )
          .toList();

      if (widget.isReturn) {
        await db.createRepReturnVoucher(
          voucherNo: voucherNo,
          repUserId: _selectedRepId!,
          createdBy: currentUser.id,
          notes: _notesController.text.trim(),
          items: inputs,
        );
      } else {
        await db.createDispatchVoucher(
          voucherNo: voucherNo,
          repUserId: _selectedRepId!,
          createdBy: currentUser.id,
          notes: _notesController.text.trim(),
          items: inputs,
        );
      }

      invalidateAllOperationalProviders(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ArgumentError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.danger,
            content: Text(e.message?.toString() ?? 'الكمية غير متوفرة.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('تعذر حفظ السند: $e'),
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
    final usersAsync = ref.watch(allUsersProvider);
    final theme = Theme.of(context);
    final reps = (usersAsync.valueOrNull ?? [])
        .where((u) => u.role == UserRole.rep)
        .toList();
    final totalPieces =
        _lines.fold<int>(0, (sum, line) => sum + line.totalPieces);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isReturn ? 'سند مرتجع عهدة من مندوب' : 'سند صرف لمندوب',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveVoucher,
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
              label: const Text('اعتماد السند'),
              style: FilledButton.styleFrom(
                backgroundColor:
                    widget.isReturn ? AppColors.accent : AppColors.primary,
              ),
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
                if (_loadingStock) const LinearProgressIndicator(),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: _selectedRepId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'المندوب *',
                                  prefixIcon:
                                      Icon(Icons.local_shipping_outlined),
                                ),
                                items: reps
                                    .map(
                                      (r) => DropdownMenuItem(
                                        value: r.id,
                                        child: Text(r.name),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) async {
                                  setState(() {
                                    _selectedRepId = val;
                                    for (final line in _lines) {
                                      line.dispose();
                                    }
                                    _lines.clear();
                                  });
                                  await _refreshAvailableStock();
                                },
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _voucherNoController,
                                      decoration: const InputDecoration(
                                        labelText: 'رقم السند',
                                        prefixIcon: Icon(Icons.tag_rounded),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _notesController,
                                      decoration: const InputDecoration(
                                        labelText: 'ملاحظات (اختياري)',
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
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: _scanBarcodeAndAdd,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: const Text('مسح باركود'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.accent,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _pickProductManually,
                            icon: const Icon(Icons.playlist_add_rounded),
                            label: const Text('اختيار صنف'),
                          ),
                          if (widget.isReturn)
                            OutlinedButton.icon(
                              onPressed: _loadAllRemainingRepStock,
                              icon: const Icon(Icons.download_rounded),
                              label: const Text('تحميل المتبقي بالعهدة'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_lines.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(
                                  widget.isReturn
                                      ? Icons.assignment_return_outlined
                                      : Icons.local_shipping_outlined,
                                  size: 44,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  widget.isReturn
                                      ? 'امسح المرتجعات أو حمّل المتبقي من عهدة المندوب'
                                      : 'امسح باركود الصنف أو اختر من القائمة لصرف العهدة',
                                  style: theme.textTheme.titleMedium,
                                  textAlign: TextAlign.center,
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
                                          tooltip: 'حذف',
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
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: SegmentedButton<String>(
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
                                              setState(() {
                                                line.setUnit(sel.first);
                                              });
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        SizedBox(
                                          width: 110,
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
                                      ],
                                    ),
                                    if (line.exceedsAvailable) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'الكمية المطلوبة (${line.totalPieces} قطعة) تتجاوز الرصيد المتاح!',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: AppColors.danger,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ] else ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        'الإجمالي: ${StockFormatter.format(line.totalPieces, line.product.piecesPerCarton)} (${line.totalPieces} قطعة)',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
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
                        child: Text(
                          '${_lines.length} أصناف • إجمالي ${StockFormatter.formatCount(totalPieces)} قطعة',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _saveVoucher,
                        icon: const Icon(Icons.save_rounded),
                        label: Text(
                          widget.isReturn ? 'تأكيد المرتجع' : 'صرف العهدة',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: widget.isReturn
                              ? AppColors.accent
                              : AppColors.primary,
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
