import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';

class RepActivityScreen extends ConsumerWidget {
  const RepActivityScreen({super.key, required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activityAsync = ref.watch(repActivityProvider(user.id));
    final theme = Theme.of(context);

    return activityAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('تعذر تحميل حركات المندوب: $e')),
      data: (activity) {
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(repActivityProvider(user.id)),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Text('تصفية اليوم وحركاتي', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'ملخص التسليمات والتحصيل النقدي لتسوية عهدة آخر اليوم',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 600 ? 2 : 1;
                  const spacing = 12.0;
                  final width =
                      (constraints.maxWidth - spacing * (cols - 1)) / cols;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      SizedBox(
                        width: width,
                        child: _ActivityMetricCard(
                          title: 'مبيعات اليوم',
                          value: StockFormatter.formatCurrency(
                            activity.todaySalesTotal,
                          ),
                          subtitle: '${activity.todaySalesCount} فاتورة اليوم',
                          icon: Icons.point_of_sale_rounded,
                          color: AppColors.info,
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: _ActivityMetricCard(
                          title: 'إجمالي المحصل اليوم',
                          value: StockFormatter.formatCurrency(
                            activity.todayCollectedTotal,
                          ),
                          subtitle:
                              'كاش: ${StockFormatter.formatCurrency(activity.todayCashCollected)} • تحويل/محفظة: ${StockFormatter.formatCurrency(activity.todayTransferCollected + activity.todayWalletCollected)}',
                          icon: Icons.payments_rounded,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              if (activity.todayCollections.isEmpty &&
                  activity.recentSales.isEmpty)
                const EmptyStateWidget(
                  assetPath: AppAssets.emptyDispatch,
                  title: 'لا توجد حركات تسليم أو تحصيل اليوم',
                  subtitle:
                      'ستظهر هنا مبيعات اليوم والتحصيلات النقدية لتسوية آخر اليوم مع الإدارة.',
                )
              else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تحصيلات اليوم (${activity.todayCollections.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (activity.todayCollections.isEmpty)
                        Text(
                          'لم يتم تسجيل تحصيلات نقدية اليوم بعد.',
                          style: theme.textTheme.bodySmall,
                        )
                      else
                        ...activity.todayCollections.map(
                          (pay) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        pay.customerName,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        '${pay.methodLabel} • ${DateFormat('HH:mm', 'ar').format(pay.createdAt)}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  StockFormatter.formatCurrency(pay.amount),
                                  style: theme.textTheme.bodyMedium?.copyWith(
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
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'أحدث فواتير التسليم (${activity.recentSales.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (activity.recentSales.isEmpty)
                        Text(
                          'لا توجد فواتير مبيعات مسجلة.',
                          style: theme.textTheme.bodySmall,
                        )
                      else
                        ...activity.recentSales.take(8).map(
                              (sale) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${sale.invoiceNo} — ${sale.customerName}',
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            DateFormat('yyyy/MM/dd HH:mm', 'ar')
                                                .format(sale.createdAt),
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      StockFormatter.formatCurrency(
                                        sale.totalAmount,
                                      ),
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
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
              ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ActivityMetricCard extends StatelessWidget {
  const _ActivityMetricCard({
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
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
