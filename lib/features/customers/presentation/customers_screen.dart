import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/stock_formatter.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../data/models/app_models.dart';
import '../../sales/presentation/new_sale_screen.dart';
import 'customer_form_sheet.dart';
import 'customer_statement_screen.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _debtOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customerBalancesProvider);
    final theme = Theme.of(context);

    return customersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('تعذر تحميل العملاء: $e')),
      data: (customers) {
        final filtered = customers.where((c) {
          if (_debtOnly && c.balanceDue <= 0) return false;
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          return c.name.toLowerCase().contains(q) ||
              c.phone.toLowerCase().contains(q) ||
              c.address.toLowerCase().contains(q);
        }).toList();

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(customerBalancesProvider),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final cols = width >= 960
                  ? 3
                  : width >= 620
                      ? 2
                      : 1;
              const spacing = 12.0;
              final pad = width >= 1024 ? 24.0 : 16.0;
              final cardWidth =
                  ((width - pad * 2) - spacing * (cols - 1)) / cols;

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(pad, 16, pad, 96),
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
                            'العملاء وكشف الحساب',
                            style: theme.textTheme.headlineSmall,
                          ),
                          Text(
                            '${filtered.length} عميل',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const NewSaleScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.point_of_sale_outlined),
                            label: const Text('فاتورة بيع'),
                          ),
                          FilledButton.icon(
                            onPressed: () =>
                                showCustomerFormModal(context: context),
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                            label: const Text('إضافة عميل'),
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
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'بحث باسم العميل أو رقم التليفون...',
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
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('الكل'),
                        selected: !_debtOnly,
                        onSelected: (_) => setState(() => _debtOnly = false),
                      ),
                      FilterChip(
                        label: const Text('عليهم مديونية'),
                        selected: _debtOnly,
                        selectedColor:
                            AppColors.danger.withValues(alpha: 0.14),
                        onSelected: (sel) => setState(() => _debtOnly = sel),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (filtered.isEmpty)
                    EmptyStateWidget(
                      assetPath: AppAssets.emptyCustomers,
                      title: 'لا يوجد عملاء مطابقون للبحث',
                      subtitle:
                          'أضف عميلاً جديداً لبدء متابعة الفواتير والدفعات.',
                      actionLabel: 'إضافة عميل جديد',
                      actionIcon: Icons.person_add_alt_1_rounded,
                      onAction: () => showCustomerFormModal(context: context),
                    )
                  else
                    Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: filtered.map((customer) {
                        return SizedBox(
                          width: cardWidth,
                          child: _CustomerCard(
                            customer: customer,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => CustomerStatementScreen(
                                    customerId: customer.id,
                                  ),
                                ),
                              );
                            },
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

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.customer, required this.onTap});

  final CustomerBalanceSummary customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasDebt = customer.balanceDue > 0;
    final badgeColor = hasDebt ? AppColors.danger : AppColors.success;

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
                children: [
                  CircleAvatar(
                    backgroundColor: badgeColor.withValues(alpha: 0.14),
                    foregroundColor: badgeColor,
                    child: Text(customer.name.characters.first),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (customer.phone.isNotEmpty)
                          Text(
                            customer.phone,
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                    Text('الرصيد:', style: theme.textTheme.bodySmall),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        hasDebt
                            ? StockFormatter.formatCurrency(customer.balanceDue)
                            : 'خالص',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: badgeColor,
                          fontWeight: FontWeight.w800,
                        ),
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
  }
}
