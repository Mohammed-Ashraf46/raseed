import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import 'new_sale_screen.dart';

class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  Future<void> _openNewSale(BuildContext context) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const NewSaleScreen()),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تم تسجيل فاتورة البيع وتحديث المخزن وحساب العميل.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filterUserId =
        currentUser.role == UserRole.rep ? currentUser.id : null;
    final salesAsync = ref.watch(salesInvoicesProvider(filterUserId));
    final theme = Theme.of(context);

    return salesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('تعذر تحميل المبيعات: $e')),
      data: (invoices) {
        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(salesInvoicesProvider(filterUserId)),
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
                      Text('البيع والتحصيل', style: theme.textTheme.headlineSmall),
                      Text(
                        currentUser.role == UserRole.rep
                            ? 'التسليم من عهدتك وتحصيل دفعات العملاء'
                            : 'مبيعات المخزن الرئيسي والمناديب',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => _openNewSale(context),
                    icon: const Icon(Icons.point_of_sale_rounded),
                    label: const Text('فاتورة بيع جديدة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (invoices.isEmpty)
                EmptyStateWidget(
                  assetPath: AppAssets.emptyCustomers,
                  title: 'لا توجد فواتير مبيعات مسجلة بعد',
                  subtitle:
                      'أنشئ فاتورة تسليم جديدة لخصم البضاعة وتحصيل المدفوعات.',
                  actionLabel: 'فاتورة بيع جديدة',
                  actionIcon: Icons.point_of_sale_rounded,
                  onAction: () => _openNewSale(context),
                )
              else
                ...invoices.map(
                  (inv) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _SaleInvoiceCard(invoice: inv),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SaleInvoiceCard extends StatelessWidget {
  const _SaleInvoiceCard({required this.invoice});

  final SalesInvoiceSummary invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateText = DateFormat('yyyy/MM/dd • HH:mm', 'ar')
        .format(invoice.createdAt);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.receipt_rounded,
            color: AppColors.primary,
          ),
        ),
        title: Text(
          '${invoice.invoiceNo} — ${invoice.customerName}',
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          '$dateText • ${invoice.warehouseName}',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              StockFormatter.formatCurrency(invoice.totalAmount),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              invoice.remainingDue > 0
                  ? 'متبقي ${StockFormatter.formatCurrency(invoice.remainingDue)}'
                  : 'مدفوعة بالكامل',
              style: theme.textTheme.labelSmall?.copyWith(
                color: invoice.remainingDue > 0
                    ? AppColors.accent
                    : AppColors.success,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        children: [
          const Divider(),
          const SizedBox(height: 8),
          ...invoice.items.map(
            (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${item.productName} (${StockFormatter.format(item.qtyPieces, item.piecesPerCarton)})',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    StockFormatter.formatCurrency(item.lineTotal),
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
