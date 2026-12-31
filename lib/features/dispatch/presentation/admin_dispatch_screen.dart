import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import 'new_dispatch_screen.dart';
import 'rep_custody_detail_screen.dart';

class AdminDispatchScreen extends ConsumerWidget {
  const AdminDispatchScreen({super.key});

  Future<void> _openDispatch(
    BuildContext context, {
    String? repUserId,
    bool isReturn = false,
  }) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NewDispatchScreen(
          initialRepUserId: repUserId,
          isReturn: isReturn,
        ),
      ),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            isReturn
                ? 'تم تسجيل مرتجع العهدة وإعادتها للمخزن الرئيسي.'
                : 'تم إصدار سند الصرف (بانتظار تأكيد المندوب).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardSummaryProvider);
    final vouchersAsync = ref.watch(dispatchVouchersProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dashboardSummaryProvider);
        ref.invalidate(dispatchVouchersProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('العُهد والصرف', style: theme.textTheme.headlineSmall),
                  Text(
                    'إدارة عُهد المناديب وأذون الصرف والمرتجعات',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _openDispatch(context, isReturn: true),
                    icon: const Icon(Icons.assignment_return_outlined),
                    label: const Text('مرتجع عهدة'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openDispatch(context),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('سند صرف جديد'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          summaryAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('تعذر تحميل العُهد: $e'),
            data: (summary) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 880 ? 2 : 1;
                  const spacing = 12.0;
                  final width =
                      (constraints.maxWidth - spacing * (cols - 1)) / cols;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: summary.repCustodies.map((rep) {
                      return SizedBox(
                        width: width,
                        child: _RepOverviewCard(
                          summary: rep,
                          onDispatch: () => _openDispatch(
                            context,
                            repUserId: rep.repUser.id,
                          ),
                          onReturn: () => _openDispatch(
                            context,
                            repUserId: rep.repUser.id,
                            isReturn: true,
                          ),
                          onDetails: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => RepCustodyDetailScreen(
                                  repUser: rep.repUser,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    }).toList(),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 20),
          Text('سجل أذون الصرف والمرتجعات', style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          vouchersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('تعذر تحميل الأذون: $e'),
            data: (vouchers) {
              if (vouchers.isEmpty) {
                return EmptyStateWidget(
                  assetPath: AppAssets.emptyDispatch,
                  title: 'لا توجد أذون صرف أو مرتجعات بعد',
                  subtitle:
                      'أصدر سند صرف جديد لتحويل البضاعة إلى عهدة أحد المناديب.',
                  actionLabel: 'سند صرف جديد',
                  actionIcon: Icons.add_rounded,
                  onAction: () => _openDispatch(context),
                );
              }
              return Column(
                children: vouchers
                    .map(
                      (v) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _VoucherTile(voucher: v),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RepOverviewCard extends StatelessWidget {
  const _RepOverviewCard({
    required this.summary,
    required this.onDispatch,
    required this.onReturn,
    required this.onDetails,
  });

  final RepCustodySummary summary;
  final VoidCallback onDispatch;
  final VoidCallback onReturn;
  final VoidCallback onDetails;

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
                CircleAvatar(
                  backgroundColor: AppColors.info.withValues(alpha: 0.14),
                  foregroundColor: AppColors.info,
                  child: Text(summary.repUser.name.characters.first),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.repUser.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        '${summary.distinctProducts} صنف • ${StockFormatter.formatCount(summary.totalPieces)} قطعة',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      StockFormatter.formatCurrency(summary.totalValue),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (summary.pendingVouchersCount > 0)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${summary.pendingVouchersCount} معلق',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onDispatch,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('سند صرف جديد'),
                ),
                OutlinedButton.icon(
                  onPressed: onReturn,
                  icon: const Icon(Icons.assignment_return_outlined, size: 18),
                  label: const Text('مرتجع عهدة'),
                ),
                TextButton.icon(
                  onPressed: onDetails,
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('تفاصيل العهدة'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VoucherTile extends StatelessWidget {
  const _VoucherTile({required this.voucher});

  final DispatchVoucherSummary voucher;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReturn = voucher.voucherType == 'return';
    final isPending = voucher.status == 'pending';
    final statusColor = isPending ? AppColors.accent : AppColors.success;
    final dateText = DateFormat('yyyy/MM/dd • HH:mm', 'ar')
        .format(voucher.createdAt);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: (isReturn ? AppColors.accent : AppColors.info)
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            isReturn
                ? Icons.assignment_return_rounded
                : Icons.local_shipping_rounded,
            color: isReturn ? AppColors.accent : AppColors.info,
          ),
        ),
        title: Text(
          '${voucher.voucherNo} — ${voucher.repName}',
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          '${isReturn ? 'مرتجع عهدة' : 'صرف عهدة'} • $dateText',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            isPending ? 'بانتظار الاستلام' : 'مستلم',
            style: theme.textTheme.labelSmall?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        children: [
          const Divider(),
          const SizedBox(height: 8),
          ...voucher.items.map(
            (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      item.productName,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    StockFormatter.format(
                      item.qtyPieces,
                      item.piecesPerCarton,
                    ),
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
