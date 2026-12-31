import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../data/models/app_models.dart';

Future<Product?> showProductFormModal({
  required BuildContext context,
  Product? existingProduct,
  String? prefillBarcode,
}) {
  return showAdaptiveModal<Product>(
    context: context,
    title: existingProduct == null ? 'إضافة صنف جديد' : 'تعديل الصنف',
    builder: (_) => _ProductFormBody(
      existingProduct: existingProduct,
      prefillBarcode: prefillBarcode,
    ),
  );
}

class _ProductFormBody extends ConsumerStatefulWidget {
  const _ProductFormBody({
    this.existingProduct,
    this.prefillBarcode,
  });

  final Product? existingProduct;
  final String? prefillBarcode;

  @override
  ConsumerState<_ProductFormBody> createState() => _ProductFormBodyState();
}

class _ProductFormBodyState extends ConsumerState<_ProductFormBody> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _categoryController;
  late final TextEditingController _piecesPerCartonController;
  late final TextEditingController _unitBarcodeController;
  late final TextEditingController _cartonBarcodeController;
  late final TextEditingController _buyPriceController;
  late final TextEditingController _sellPriceController;
  late final TextEditingController _minStockController;

  bool _isSaving = false;
  String? _errorMessage;

  static const List<String> _suggestedCategories = [
    'زيوت وسمن',
    'بقوليات وحبوب',
    'مشروبات',
    'مكرونة',
    'معلبات',
    'ألبان',
    'منظفات',
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.existingProduct;
    _nameController = TextEditingController(text: p?.name ?? '');
    _codeController = TextEditingController(text: p?.code ?? '');
    _categoryController = TextEditingController(text: p?.category ?? 'عام');
    _piecesPerCartonController = TextEditingController(
      text: (p?.piecesPerCarton ?? 12).toString(),
    );
    _unitBarcodeController = TextEditingController(
      text: p?.unitBarcode ?? widget.prefillBarcode ?? '',
    );
    _cartonBarcodeController = TextEditingController(
      text: p?.cartonBarcode ?? '',
    );
    _buyPriceController = TextEditingController(
      text: p != null ? p.buyPrice.toStringAsFixed(2) : '',
    );
    _sellPriceController = TextEditingController(
      text: p != null ? p.sellPrice.toStringAsFixed(2) : '',
    );
    _minStockController = TextEditingController(
      text: (p?.minStockPieces ?? 24).toString(),
    );

    if (p == null) {
      _generateNextCode();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _categoryController.dispose();
    _piecesPerCartonController.dispose();
    _unitBarcodeController.dispose();
    _cartonBarcodeController.dispose();
    _buyPriceController.dispose();
    _sellPriceController.dispose();
    _minStockController.dispose();
    super.dispose();
  }

  Future<void> _generateNextCode() async {
    final db = ref.read(appDatabaseProvider);
    final nextCode = await db.getNextProductCode();
    if (mounted && _codeController.text.trim().isEmpty) {
      _codeController.text = nextCode;
    }
  }

  Future<void> _forceGenerateCode() async {
    final db = ref.read(appDatabaseProvider);
    final nextCode = await db.getNextProductCode();
    if (mounted) {
      _codeController.text = nextCode;
    }
  }

  Future<void> _scanIntoField(
    TextEditingController controller,
    String title,
  ) async {
    final code = await BarcodeScannerHelper.scan(context, title: title);
    if (code != null && mounted) {
      setState(() {
        controller.text = code;
        _errorMessage = null;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final db = ref.read(appDatabaseProvider);
      final saved = await db.upsertProduct(
        id: widget.existingProduct?.id,
        code: _codeController.text.trim(),
        name: _nameController.text.trim(),
        category: _categoryController.text.trim(),
        unitBarcode: _unitBarcodeController.text.trim(),
        cartonBarcode: _cartonBarcodeController.text.trim(),
        piecesPerCarton:
            int.tryParse(_piecesPerCartonController.text.trim()) ?? 1,
        buyPrice: double.tryParse(_buyPriceController.text.trim()) ?? 0.0,
        sellPrice: double.tryParse(_sellPriceController.text.trim()) ?? 0.0,
        minStockPieces: int.tryParse(_minStockController.text.trim()) ?? 0,
      );

      ref.invalidate(productsWithStockProvider);
      ref.invalidate(dashboardSummaryProvider);

      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } on ArgumentError catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message?.toString() ?? 'تحقق من البيانات المدخلة.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'تعذر حفظ الصنف: $e';
        });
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
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.danger,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'اسم الصنف *',
              hintText: 'مثال: زيت ذرة نقي 1 لتر',
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'أدخل اسم الصنف';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: _codeController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'الكود *',
                    hintText: 'PRD-109',
                    prefixIcon: const Icon(Icons.tag_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'توليد كود تلقائي',
                      onPressed: _forceGenerateCode,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 20),
                    ),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'أدخل الكود';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _piecesPerCartonController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'قطع / كرتونة *',
                    prefixIcon: Icon(Icons.grid_view_rounded),
                  ),
                  validator: (val) {
                    final parsed = int.tryParse(val?.trim() ?? '');
                    if (parsed == null || parsed < 1) {
                      return '>= 1';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _categoryController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'التصنيف',
              prefixIcon: Icon(Icons.category_outlined),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _suggestedCategories.map((cat) {
              return ActionChip(
                label: Text(cat),
                onPressed: () {
                  setState(() => _categoryController.text = cat);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _unitBarcodeController,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'باركود القطعة',
              hintText: 'اختياري (فريد)',
              prefixIcon: const Icon(Icons.qr_code_rounded),
              suffixIcon: IconButton(
                tooltip: 'مسح باركود القطعة',
                onPressed: () => _scanIntoField(
                  _unitBarcodeController,
                  'مسح باركود القطعة',
                ),
                icon: const Icon(Icons.qr_code_scanner_rounded),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _cartonBarcodeController,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'باركود الكرتونة',
              hintText: 'اختياري (فريد)',
              prefixIcon: const Icon(Icons.inventory_rounded),
              suffixIcon: IconButton(
                tooltip: 'مسح باركود الكرتونة',
                onPressed: () => _scanIntoField(
                  _cartonBarcodeController,
                  'مسح باركود الكرتونة',
                ),
                icon: const Icon(Icons.qr_code_scanner_rounded),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _buyPriceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'سعر الشراء *',
                    suffixText: 'ج.م',
                  ),
                  validator: (val) {
                    final parsed = double.tryParse(val?.trim() ?? '');
                    if (parsed == null || parsed < 0) {
                      return 'سعر غير صالح';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _sellPriceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'سعر البيع *',
                    suffixText: 'ج.م',
                  ),
                  validator: (val) {
                    final parsed = double.tryParse(val?.trim() ?? '');
                    if (parsed == null || parsed < 0) {
                      return 'سعر غير صالح';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _minStockController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'الحد الأدنى للتنبيه (بالقطعة)',
              prefixIcon: Icon(Icons.notifications_active_outlined),
            ),
            validator: (val) {
              final parsed = int.tryParse(val?.trim() ?? '');
              if (parsed == null || parsed < 0) {
                return 'أدخل رقم صحيح >= 0';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('إلغاء'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    widget.existingProduct == null
                        ? 'حفظ الصنف'
                        : 'حفظ التعديلات',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
