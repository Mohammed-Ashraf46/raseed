import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../data/models/app_models.dart';
import '../../dispatch/presentation/new_dispatch_screen.dart';
import '../../purchases/presentation/new_purchase_screen.dart';
import 'product_form_sheet.dart';

Future<void> handleGlobalQuickScan(BuildContext context, WidgetRef ref) async {
  final code = await BarcodeScannerHelper.scan(
    context,
    title: 'مسح باركود سريع',
  );
  if (code == null || !context.mounted) return;

  final db = ref.read(appDatabaseProvider);
  final result = await db.findProductByBarcodeOrCode(code);
  if (!context.mounted) return;

  if (result == null) {
    final shouldAdd = await showAdaptiveModal<bool>(
      context: context,
      title: 'صنف غير مسجل',
      builder: (modalContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'لم يتم العثور على صنف بالرمز "$code". هل ترغب في إضافته الآن؟',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(modalContext).pop(false),
                  child: const Text('إغلاق'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(modalContext).pop(true),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة صنف'),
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
    if (shouldAdd == true && context.mounted) {
      await showProductFormModal(context: context, prefillBarcode: code);
    }
    return;
  }

  await showQuickProductCard(
    context: context,
    ref: ref,
    details: result.details,
    isCartonBarcode: result.isCartonBarcode,
  );
}

Future<void> showQuickProductCard({
  required BuildContext context,
  required WidgetRef ref,
  required ProductWithStock details,
  bool isCartonBarcode = false,
}) {
  return showAdaptiveModal<void>(
    context: context,
    title: 'بطاقة الصنف السريعة',
    builder: (modalContext) => _QuickProductCardBody(
      details: details,
      isCartonBarcode: isCartonBarcode,
      onAddPurchase: () {
        Navigator.of(modalContext).pop();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => NewPurchaseScreen(
              initialProduct: details.product,
              initialIsCarton: isCartonBarcode,
            ),
          ),
        );
      },
      onDispatchToRep: () {
        Navigator.of(modalContext).pop();
        final currentUser = ref.read(currentUserProvider).valueOrNull;
        if (currentUser?.role == UserRole.admin) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => NewDispatchScreen(
                initialProduct: details.product,
                initialIsCarton: isCartonBarcode,
              ),
            ),
          );
        } else {
          ref.read(activeTabIndexProvider.notifier).state = 1;
        }
      },
    ),
  );
}

class _QuickProductCardBody extends StatelessWidget {
  const _QuickProductCardBody({
    required this.details,
    required this.isCartonBarcode,
    required this.onAddPurchase,
    required this.onDispatchToRep,
  });

  final ProductWithStock details;
  final bool isCartonBarcode;
  final VoidCallback onAddPurchase;
  final VoidCallback onDispatchToRep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final product = details.product;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.inventory_2_rounded,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${product.code} • ${product.category}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (isCartonBarcode) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.info.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'تم التعرف على باركود الكرتونة (${product.piecesPerCarton} قطعة)',
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.info,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (details.isLowStock ? AppColors.danger : AppColors.primary)
                .withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color:
                  (details.isLowStock ? AppColors.danger : AppColors.primary)
                      .withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'رصيد المخزن الرئيسي',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      StockFormatter.format(
                        details.mainStockPieces,
                        product.piecesPerCarton,
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: details.isLowStock
                            ? AppColors.danger
                            : AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${details.mainStockPieces} قطعة • الحد الأدنى ${product.minStockPieces}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (details.isLowStock)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'نواقص',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'تفاصيل العبوة والأسعار',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  Text('الكرتونة: ${product.piecesPerCarton} قطعة'),
                  Text(
                    'الشراء: ${StockFormatter.formatCurrency(product.buyPrice)}',
                  ),
                  Text(
                    'البيع: ${StockFormatter.formatCurrency(product.sellPrice)}',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (product.unitBarcode != null ||
                  product.cartonBarcode != null) ...[
                const SizedBox(height: 8),
                Text(
                  'باركود القطعة: ${product.unitBarcode ?? '—'} • الكرتونة: ${product.cartonBarcode ?? '—'}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'عُهد المناديب',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (details.repBalances.isEmpty)
                Text('لا يوجد مناديب مسجلون.', style: theme.textTheme.bodySmall)
              else
                ...details.repBalances.map(
                  (rep) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            rep.repUser.name,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          StockFormatter.format(
                            rep.quantityPieces,
                            product.piecesPerCarton,
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: rep.quantityPieces > 0
                                ? AppColors.info
                                : theme.textTheme.bodySmall?.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: onAddPurchase,
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: const Text('إضافة شراء'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onDispatchToRep,
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('صرف لمندوب'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
