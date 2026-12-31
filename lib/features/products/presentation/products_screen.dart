import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import 'product_form_sheet.dart';
import 'quick_product_card_sheet.dart';
import 'quick_stock_audit_sheet.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _lowStockOnly = false;
  String? _selectedCategory;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _scanIntoSearch() async {
    final code = await BarcodeScannerHelper.scan(
      context,
      title: 'بحث بالباركود',
    );
    if (code == null || !mounted) return;
    setState(() {
      _searchController.text = code;
      _searchQuery = code.trim();
    });
  }

  Future<void> _openQuickCard(ProductWithStock item) async {
    final db = ref.read(appDatabaseProvider);
    final fullDetails =
        await db.getProductDetailsById(item.product.id) ?? item;
    if (!mounted) return;
    await showQuickProductCard(
      context: context,
      ref: ref,
      details: fullDetails,
    );
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsWithStockProvider);
    final theme = Theme.of(context);

    return productsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text('تعذر تحميل الأصناف: $err'),
      ),
      data: (products) {
        final categories = products
            .map((e) => e.product.category)
            .where((c) => c.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();

        final filtered = products.where((item) {
          if (_lowStockOnly && !item.isLowStock) return false;
          if (_selectedCategory != null &&
              item.product.category != _selectedCategory) {
            return false;
          }
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          return item.product.name.toLowerCase().contains(q) ||
              item.product.code.toLowerCase().contains(q) ||
              (item.product.unitBarcode?.toLowerCase().contains(q) ?? false) ||
              (item.product.cartonBarcode?.toLowerCase().contains(q) ?? false);
        }).toList();

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(productsWithStockProvider),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width >= 1024
                  ? 3
                  : width >= 620
                      ? 2
                      : 1;
              const spacing = 12.0;
              final horizontalPad = width >= 1024 ? 24.0 : 16.0;
              final cardWidth =
                  ((width - horizontalPad * 2) - spacing * (columns - 1)) /
                      columns;

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  16,
                  horizontalPad,
                  96,
                ),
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
                          Text(
                            'الأصناف والتكويد',
                            style: theme.textTheme.headlineSmall,
                          ),
                          Text(
                            '${filtered.length} من ${products.length} صنف',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => showQuickStockAuditModal(context),
                            icon: const Icon(Icons.fact_check_outlined),
                            label: const Text('جرد سريع بالكاميرا'),
                          ),
                          FilledButton.icon(
                            onPressed: () => showProductFormModal(
                              context: context,
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('إضافة صنف'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _searchController,
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'بحث بالاسم، الكود، أو الباركود...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              tooltip: 'مسح البحث',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                          IconButton(
                            tooltip: 'مسح باركود للبحث',
                            onPressed: _scanIntoSearch,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('الكل'),
                          selected: !_lowStockOnly && _selectedCategory == null,
                          onSelected: (_) {
                            setState(() {
                              _lowStockOnly = false;
                              _selectedCategory = null;
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('نواقص المخزون'),
                          selected: _lowStockOnly,
                          selectedColor:
                              AppColors.danger.withValues(alpha: 0.16),
                          onSelected: (selected) {
                            setState(() => _lowStockOnly = selected);
                          },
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
                  const SizedBox(height: 16),
                  if (filtered.isEmpty)
                    EmptyStateWidget(
                      assetPath: AppAssets.emptyProducts,
                      title: 'لا توجد أصناف مطابقة للبحث',
                      subtitle: 'جرّب مسح الفلاتر أو أضف صنفاً جديداً الآن.',
                      actionLabel: 'إضافة صنف جديد',
                      actionIcon: Icons.add_rounded,
                      onAction: () => showProductFormModal(context: context),
                    )
                  else
                    Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: filtered.map((item) {
                        return SizedBox(
                          width: cardWidth,
                          child: _ProductCard(
                            item: item,
                            onTap: () => _openQuickCard(item),
                            onEdit: () => showProductFormModal(
                              context: context,
                              existingProduct: item.product,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.item,
    required this.onTap,
    required this.onEdit,
  });

  final ProductWithStock item;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final product = item.product;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${product.code} • ${product.category}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تعديل الصنف',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: (item.isLowStock
                              ? AppColors.danger
                              : AppColors.primary)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      StockFormatter.format(
                        item.mainStockPieces,
                        product.piecesPerCarton,
                      ),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: item.isLowStock
                            ? AppColors.danger
                            : AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (item.isLowStock)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.danger,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'نواقص',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'البيع: ${StockFormatter.formatCurrency(product.sellPrice)}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'الكرتونة: ${product.piecesPerCarton} ق',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
