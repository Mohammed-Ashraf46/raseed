import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../data/models/app_models.dart';

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardSummaryProvider);

    return summaryAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.danger),
              const SizedBox(height: 12),
              Text(
                'تعذر تحميل بيانات لوحة التحكم',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                '$err',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => ref.invalidate(dashboardSummaryProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
      data: (summary) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(dashboardSummaryProvider),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final kpiColumns = width >= 1024
                ? 4
                : width >= 600
                    ? 2
                    : 2;
            final horizontalPad = width >= 1024 ? 24.0 : 16.0;

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                16,
                horizontalPad,
                96,
              ),
              children: [
                _HeaderRow(
                  mainPieces: summary.mainStockTotalPieces,
                  mainValue: summary.mainStockTotalValue,
                  onRefresh: () => ref.invalidate(dashboardSummaryProvider),
                ),
                const SizedBox(height: 16),
                _KpiGrid(
                  columns: kpiColumns,
                  summary: summary,
                ),
                const SizedBox(height: 20),
                if (width >= 900)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _LowStockSection(items: summary.lowStockItems),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _RepCustodySection(
                          custodies: summary.repCustodies,
                        ),
                      ),
                    ],
                  )
                else ...[
                  _LowStockSection(items: summary.lowStockItems),
                  const SizedBox(height: 16),
                  _RepCustodySection(custodies: summary.repCustodies),
                ],
                const SizedBox(height: 16),
                if (width >= 900)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _CustomerReceivablesSection(
                          customers: summary.customerBalances,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _RecentMovementsSection(
                          movements: summary.recentMovements,
                        ),
                      ),
                    ],
                  )
                else ...[
                  _CustomerReceivablesSection(
                    customers: summary.customerBalances,
                  ),
                  const SizedBox(height: 16),
                  _RecentMovementsSection(
                    movements: summary.recentMovements,
                  ),
                ],
                const SizedBox(height: 16),
                _RecentPaymentsSection(payments: summary.recentPayments),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.mainPieces,
    required this.mainValue,
    required this.onRefresh,
  });

  final int mainPieces;
  final double mainValue;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF115E59)],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.lightBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    AppAssets.splashLogo,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ملخص اليوم — رصيد',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'المخزن الرئيسي: ${StockFormatter.formatCount(mainPieces)} قطعة • قيمة التكلفة ${StockFormatter.formatCurrency(mainValue)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('تحديث'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({
    required this.columns,
    required this.summary,
  });

  final int columns;
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _KpiCardData(
        title: 'إجمالي الأصناف',
        value: StockFormatter.formatCount(summary.totalProductsCount),
        subtitle: 'صنف نشط بالنظام',
        icon: Icons.inventory_2_rounded,
        color: AppColors.primary,
      ),
      _KpiCardData(
        title: 'تنبيهات النواقص',
        value: StockFormatter.formatCount(summary.lowStockCount),
        subtitle: summary.lowStockCount > 0
            ? 'تحتاج إعادة توريد'
            : 'المخزون آمن',
        icon: Icons.warning_amber_rounded,
        color: summary.lowStockCount > 0 ? AppColors.danger : AppColors.success,
      ),
      _KpiCardData(
        title: 'إجمالي عُهد المناديب',
        value: StockFormatter.formatCurrency(summary.totalRepCustodyValue),
        subtitle:
            '${StockFormatter.formatCount(summary.totalRepCustodyPieces)} قطعة لدى ${summary.repCustodies.length} مندوب',
        icon: Icons.local_shipping_rounded,
        color: AppColors.info,
      ),
      _KpiCardData(
        title: 'إجمالي مستحقات العملاء',
        value: StockFormatter.formatCurrency(summary.totalCustomerReceivables),
        subtitle: 'صافي المديونيات المفتوحة',
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.accent,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map(
                (card) => SizedBox(
                  width: itemWidth,
                  child: _KpiCard(data: card),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _KpiCardData {
  const _KpiCardData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.data});

  final _KpiCardData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: data.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(data.icon, color: data.color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    data.title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                data.value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              data.subtitle,
              style: theme.textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _LowStockSection extends StatelessWidget {
  const _LowStockSection({required this.items});

  final List<LowStockItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.danger,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تنبيهات النواقص (${items.length})',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'جميع الأصناف فوق الحد الأدنى للمخزون.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.product.name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'الحد الأدنى: ${StockFormatter.format(item.product.minStockPieces, item.product.piecesPerCarton)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          flex: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              StockFormatter.format(
                                item.mainQuantityPieces,
                                item.product.piecesPerCarton,
                              ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RepCustodySection extends StatelessWidget {
  const _RepCustodySection({required this.custodies});

  final List<RepCustodySummary> custodies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.badge_rounded,
                  color: AppColors.info,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'عُهد المناديب',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (custodies.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'لا يوجد مناديب مسجلون حالياً.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              ...custodies.map(
                (rep) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.dividerTheme.color ?? AppColors.lightBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.info.withValues(alpha: 0.14),
                          foregroundColor: AppColors.info,
                          child: Text(rep.repUser.name.characters.first),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rep.repUser.name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${rep.distinctProducts} صنف • ${StockFormatter.formatCount(rep.totalPieces)} قطعة',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              StockFormatter.formatCurrency(rep.totalValue),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            if (rep.pendingVouchersCount > 0)
                              Text(
                                '${rep.pendingVouchersCount} إذن معلق',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.accent,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CustomerReceivablesSection extends StatelessWidget {
  const _CustomerReceivablesSection({required this.customers});

  final List<CustomerBalanceSummary> customers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'أرصدة العملاء',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (customers.isEmpty)
              Text('لا يوجد عملاء مسجلون.', style: theme.textTheme.bodySmall)
            else
              ...customers.map(
                (customer) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              customer.name,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (customer.phone.isNotEmpty)
                              Text(
                                customer.phone,
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      Text(
                        customer.balanceDue > 0
                            ? StockFormatter.formatCurrency(customer.balanceDue)
                            : 'خالص',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: customer.balanceDue > 0
                              ? AppColors.accent
                              : AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecentMovementsSection extends StatelessWidget {
  const _RecentMovementsSection({required this.movements});

  final List<RecentMovementItem> movements;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.swap_vert_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'أحدث حركات المخزون',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (movements.isEmpty)
              Text('لا توجد حركات مسجلة بعد.', style: theme.textTheme.bodySmall)
            else
              ...movements.map(
                (m) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        m.qtyPieces >= 0
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        size: 18,
                        color: m.qtyPieces >= 0
                            ? AppColors.success
                            : AppColors.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.productName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${m.movementLabel} • ${m.warehouseName}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${m.qtyPieces >= 0 ? '+' : ''}${StockFormatter.format(m.qtyPieces, m.piecesPerCarton)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: m.qtyPieces >= 0
                              ? AppColors.success
                              : AppColors.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecentPaymentsSection extends StatelessWidget {
  const _RecentPaymentsSection({required this.payments});

  final List<RecentPaymentItem> payments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.payments_rounded,
                  color: AppColors.success,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'أحدث التحصيلات من العملاء',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (payments.isEmpty)
              Text('لا توجد دفعات مسجلة بعد.', style: theme.textTheme.bodySmall)
            else
              ...payments.map(
                (p) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.customerName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${p.methodLabel} • المحصل: ${p.collectorName}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '+${StockFormatter.formatCurrency(p.amount)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
