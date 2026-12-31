import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import 'new_purchase_screen.dart';

class PurchasesScreen extends ConsumerWidget {
  const PurchasesScreen({super.key});

  Future<void> _openNewPurchase(BuildContext context) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const NewPurchaseScreen()),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تم حفظ فاتورة المشتريات وتحديث المخزن الرئيسي.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync = ref.watch(purchaseInvoicesProvider);
    final theme = Theme.of(context);

    return invoicesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text('تعذر تحميل فواتير المشتريات: $err'),
      ),
      data: (invoices) {
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(purchaseInvoicesProvider),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('سجل المشتريات', style: theme.textTheme.headlineSmall),
                      Text(
                        '${invoices.length} فاتورة توريد مسجلة',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => _openNewPurchase(context),
                    icon: const Icon(Icons.add_shopping_cart_rounded),
                    label: const Text('فاتورة مشتريات جديدة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (invoices.isEmpty)
                EmptyStateWidget(
                  assetPath: AppAssets.emptyProducts,
                  title: 'لا توجد فواتير مشتريات بعد',
                  subtitle:
                      'ابدأ بتسجيل أول فاتورة توريد لتحديث أرصدة المخزن الرئيسي.',
                  actionLabel: 'فاتورة مشتريات جديدة',
                  actionIcon: Icons.add_shopping_cart_rounded,
                  onAction: () => _openNewPurchase(context),
                )
              else
                ...invoices.map(
                  (inv) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _PurchaseInvoiceCard(invoice: inv),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PurchaseInvoiceCard extends StatelessWidget {
  const _PurchaseInvoiceCard({required this.invoice});

  final PurchaseInvoiceSummary invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateText = DateFormat('yyyy/MM/dd • HH:mm', 'ar')
        .format(invoice.createdAt);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            color: AppColors.primary,
          ),
        ),
        title: Text(
          '${invoice.invoiceNo} — ${invoice.supplierName}',
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          '$dateText • ${invoice.items.length} أصناف',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Text(
          StockFormatter.formatCurrency(invoice.totalAmount),
          style: theme.textTheme.titleMedium?.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
        children: [
          const Divider(),
          const SizedBox(height: 8),
          if (invoice.notes.isNotEmpty) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'ملاحظات: ${invoice.notes}',
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 8),
          ],
          ...invoice.items.map(
            (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.productName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${StockFormatter.format(item.qtyPieces, item.piecesPerCarton)} (${item.qtyPieces} قطعة) × ${StockFormatter.formatCurrency(item.unitCost)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    StockFormatter.formatCurrency(item.lineSubtotal),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
