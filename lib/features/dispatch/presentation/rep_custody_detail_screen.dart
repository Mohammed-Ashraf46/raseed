import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import 'new_dispatch_screen.dart';

class RepCustodyDetailScreen extends ConsumerWidget {
  const RepCustodyDetailScreen({super.key, required this.repUser});

  final AppUser repUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breakdownAsync = ref.watch(repCustodyBreakdownProvider(repUser.id));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('تفاصيل عهدة: ${repUser.name}'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: breakdownAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر تحميل التفاصيل: $e')),
              data: (items) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => NewDispatchScreen(
                                  initialRepUserId: repUser.id,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('سند صرف جديد'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => NewDispatchScreen(
                                  initialRepUserId: repUser.id,
                                  isReturn: true,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.assignment_return_outlined),
                          label: const Text('مرتجع عهدة'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (items.isEmpty)
                      EmptyStateWidget(
                        assetPath: AppAssets.emptyDispatch,
                        title: 'لا توجد حركات عهدة مسجلة لهذا المندوب',
                        subtitle:
                            'أصدر سند صرف جديد لتسليم بضاعة إلى عهدة المندوب.',
                        actionLabel: 'سند صرف جديد',
                        actionIcon: Icons.add_rounded,
                        onAction: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => NewDispatchScreen(
                                initialRepUserId: repUser.id,
                              ),
                            ),
                          );
                        },
                      )
                    else
                      ...items.map((item) {
                        final pack = item.product.piecesPerCarton;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.product.name,
                                          style: theme.textTheme.titleMedium,
                                        ),
                                      ),
                                      Text(
                                        item.product.code,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      _StatChip(
                                        label: 'استلم',
                                        value: StockFormatter.format(
                                          item.dispatchedPieces,
                                          pack,
                                        ),
                                        color: AppColors.info,
                                      ),
                                      _StatChip(
                                        label: 'باع',
                                        value: StockFormatter.format(
                                          item.soldPieces,
                                          pack,
                                        ),
                                        color: AppColors.success,
                                      ),
                                      _StatChip(
                                        label: 'مرتجع',
                                        value: StockFormatter.format(
                                          item.returnedPieces,
                                          pack,
                                        ),
                                        color: AppColors.accent,
                                      ),
                                      _StatChip(
                                        label: 'المتبقي معه حالياً',
                                        value: StockFormatter.format(
                                          item.remainingPieces,
                                          pack,
                                        ),
                                        color: AppColors.primary,
                                        highlighted: true,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: highlighted ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: highlighted
            ? Border.all(color: color.withValues(alpha: 0.35))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: highlighted ? color : null,
            ),
          ),
        ],
      ),
    );
  }
}
