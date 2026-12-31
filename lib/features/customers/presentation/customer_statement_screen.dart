import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import '../../sales/presentation/new_sale_screen.dart';
import 'customer_form_sheet.dart';
import 'record_payment_sheet.dart';

class CustomerStatementScreen extends ConsumerWidget {
  const CustomerStatementScreen({super.key, required this.customerId});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statementAsync = ref.watch(customerStatementProvider(customerId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('كشف حساب العميل'),
        actions: [
          statementAsync.maybeWhen(
            data: (stmt) => IconButton(
              tooltip: 'تعديل بيانات العميل',
              onPressed: () => showCustomerFormModal(
                context: context,
                existingCustomer: stmt.customer,
              ),
              icon: const Icon(Icons.edit_outlined),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: statementAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر تحميل كشف الحساب: $e')),
              data: (statement) {
                final s = statement.summary;
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(customerStatementProvider(customerId)),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                statement.customer.name,
                                style: theme.textTheme.headlineSmall,
                              ),
                              if (statement.customer.phone.isNotEmpty ||
                                  statement.customer.address.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (statement.customer.phone.isNotEmpty)
                                      statement.customer.phone,
                                    if (statement.customer.address.isNotEmpty)
                                      statement.customer.address,
                                  ].join(' • '),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: 16),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final isNarrow = constraints.maxWidth < 520;
                                  final itemWidth = isNarrow
                                      ? constraints.maxWidth
                                      : (constraints.maxWidth - 20) / 3;
                                  return Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      _SummaryMetric(
                                        width: itemWidth,
                                        label: 'إجمالي المسحوبات',
                                        value: StockFormatter.formatCurrency(
                                          s.totalInvoiced,
                                        ),
                                        color: AppColors.info,
                                      ),
                                      _SummaryMetric(
                                        width: itemWidth,
                                        label: 'إجمالي المدفوعات',
                                        value: StockFormatter.formatCurrency(
                                          s.totalPaid,
                                        ),
                                        color: AppColors.success,
                                      ),
                                      _SummaryMetric(
                                        width: itemWidth,
                                        label: 'الرصيد المتبقي',
                                        value: StockFormatter.formatCurrency(
                                          s.balanceDue,
                                        ),
                                        color: s.balanceDue > 0
                                            ? AppColors.danger
                                            : AppColors.success,
                                      ),
                                    ],
                                  );
                                },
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
                            onPressed: () async {
                              final saved = await showRecordPaymentModal(
                                context: context,
                                customerId: s.id,
                                customerName: s.name,
                                currentBalanceDue: s.balanceDue,
                              );
                              if (saved == true && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text('تم تسجيل الدفعة بنجاح.'),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.payments_rounded),
                            label: const Text('تسجيل دفعة جديدة'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => NewSaleScreen(
                                    initialCustomerId: s.id,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.add_shopping_cart_rounded),
                            label: const Text('فاتورة بيع جديدة'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'سجل الحركات (${statement.entries.length})',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      if (statement.entries.isEmpty)
                        const EmptyStateWidget(
                          assetPath: AppAssets.emptyCustomers,
                          title: 'لا توجد حركات مالية مسجلة لهذا العميل',
                          subtitle:
                              'ستظهر هنا كل فواتير المبيعات والدفعات المحصلة بترتيب زمني.',
                        )
                      else
                        ...statement.entries.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _LedgerEntryCard(entry: entry),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.width,
    required this.label,
    required this.value,
    required this.color,
  });

  final double width;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerEntryCard extends StatelessWidget {
  const _LedgerEntryCard({required this.entry});

  final CustomerLedgerStatementEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isInvoice = entry.entryType == 'invoice';
    final isPayment = entry.entryType == 'payment';
    final color = isInvoice
        ? AppColors.info
        : isPayment
            ? AppColors.success
            : AppColors.accent;
    final dateText =
        DateFormat('yyyy/MM/dd • HH:mm', 'ar').format(entry.createdAt);

    final titleText = isInvoice
        ? (entry.invoiceNo != null
            ? 'فاتورة مبيعات (${entry.invoiceNo})'
            : 'فاتورة مبيعات')
        : isPayment
            ? 'دفعة تحصيل'
            : 'مرتجع';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isInvoice
                        ? Icons.receipt_long_rounded
                        : Icons.payments_rounded,
                    color: color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titleText, style: theme.textTheme.titleMedium),
                      Text(
                        '$dateText • المحصل: ${entry.collectorName}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isInvoice ? '+' : '-'}${StockFormatter.formatCurrency(entry.amount)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (isPayment)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          paymentMethodLabel(entry.paymentMethod),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (entry.notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(entry.notes, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الرصيد بعد الحركة:',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  StockFormatter.formatCurrency(entry.runningBalance),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: entry.runningBalance > 0
                        ? AppColors.danger
                        : AppColors.success,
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
