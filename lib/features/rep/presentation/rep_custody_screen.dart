import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';

class RepCustodyScreen extends ConsumerStatefulWidget {
  const RepCustodyScreen({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<RepCustodyScreen> createState() => _RepCustodyScreenState();
}

class _RepCustodyScreenState extends ConsumerState<RepCustodyScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedCategory;
  String? _confirmingVoucherId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmVoucher(DispatchVoucherSummary voucher) async {
    setState(() => _confirmingVoucherId = voucher.id);
    try {
      final db = ref.read(appDatabaseProvider);
      await db.confirmDispatchVoucher(
        voucherId: voucher.id,
        repUserId: widget.user.id,
      );
      invalidateAllOperationalProviders(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تم تأكيد استلام إذن الصرف ${voucher.voucherNo}.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _confirmingVoucherId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stockAsync = ref.watch(repCustodyStockProvider(widget.user.id));
    final pendingAsync = ref.watch(pendingRepVouchersProvider(widget.user.id));
    final theme = Theme.of(context);

    return stockAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text('تعذر تحميل العهدة: $err'),
      ),
      data: (items) {
        final totalPieces = items.fold<int>(
          0,
          (sum, item) => sum + item.quantityPieces,
        );
        final totalValue = items.fold<double>(
          0.0,
          (sum, item) => sum + item.totalSellValue,
        );

        final categories = items
            .map((e) => e.product.category)
            .where((c) => c.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();

        final filtered = items.where((item) {
          if (_selectedCategory != null &&
              item.product.category != _selectedCategory) {
            return false;
          }
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          return item.product.name.toLowerCase().contains(q) ||
              item.product.code.toLowerCase().contains(q) ||
              (item.product.unitBarcode?.contains(q) ?? false) ||
              (item.product.cartonBarcode?.contains(q) ?? false);
        }).toList();

        final pendingVouchers = pendingAsync.valueOrNull ?? const [];

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(repCustodyStockProvider(widget.user.id));
            ref.invalidate(pendingRepVouchersProvider(widget.user.id));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              if (pendingVouchers.isNotEmpty) ...[
                ...pendingVouchers.map(
                  (voucher) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: AppColors.accent.withValues(alpha: 0.08),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: AppColors.accent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.notifications_active_rounded,
                                  color: AppColors.accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'إذن صرف جديد بانتظار الاستلام (${voucher.voucherNo})',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      color: AppColors.accent,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ...voucher.items.map(
                              (item) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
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
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _confirmingVoucherId == voucher.id
                                    ? null
                                    : () => _confirmVoucher(voucher),
                                icon: _confirmingVoucherId == voucher.id
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.check_circle_rounded),
                                label: const Text('تأكيد الاستلام'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runSpacing: 12,
                    spacing: 16,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'عهدة المندوب: ${widget.user.name}',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${items.length} صنف • ${StockFormatter.formatCount(totalPieces)} قطعة',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'القيمة البيعية للعهدة',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            StockFormatter.formatCurrency(totalValue),
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                decoration: InputDecoration(
                  hintText: 'بحث في عهدتي بالاسم أو الكود...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              ),
              if (categories.isNotEmpty) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('الكل'),
                        selected: _selectedCategory == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      ...categories.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(cat),
                            selected: _selectedCategory == cat,
                            onSelected: (selected) {
                              setState(() {
                                _selectedCategory = selected ? cat : null;
                              });
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                EmptyStateWidget(
                  assetPath: AppAssets.emptyDispatch,
                  title: items.isEmpty
                      ? 'لا توجد أصناف في عهدتك حالياً'
                      : 'لا توجد أصناف مطابقة للبحث',
                  subtitle: items.isEmpty
                      ? 'ستظهر الأصناف المصروفة لك فور تأكيد استلام إذن الصرف.'
                      : 'جرّب تغيير كلمة البحث أو التصنيف المحدد.',
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 900 ? 2 : 1;
                    const spacing = 12.0;
                    final width =
                        (constraints.maxWidth - spacing * (columns - 1)) /
                            columns;

                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: filtered.map((item) {
                        return SizedBox(
                          width: width,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.inventory_rounded,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.product.name,
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${item.product.category} • سعر الوحدة ${StockFormatter.formatCurrency(item.product.sellPrice)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          StockFormatter.format(
                                            item.quantityPieces,
                                            item.product.piecesPerCarton,
                                          ),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
