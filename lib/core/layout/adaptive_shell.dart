import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_models.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/dashboard/presentation/admin_dashboard_screen.dart';
import '../../features/dispatch/presentation/admin_dispatch_screen.dart';
import '../../features/products/presentation/products_screen.dart';
import '../../features/products/presentation/quick_product_card_sheet.dart';
import '../../features/purchases/presentation/purchases_screen.dart';
import '../../features/rep/presentation/rep_activity_screen.dart';
import '../../features/rep/presentation/rep_custody_screen.dart';
import '../../features/sales/presentation/sales_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../constants/app_assets.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_modal.dart';

class _NavDestinationSpec {
  const _NavDestinationSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function(AppUser currentUser) builder;
}

class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key});

  List<_NavDestinationSpec> _destinationsForRole(UserRole role) {
    if (role == UserRole.admin) {
      return [
        _NavDestinationSpec(
          label: 'الرئيسية',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
          builder: (_) => const AdminDashboardScreen(),
        ),
        _NavDestinationSpec(
          label: 'الأصناف',
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2_rounded,
          builder: (_) => const ProductsScreen(),
        ),
        _NavDestinationSpec(
          label: 'المشتريات',
          icon: Icons.add_shopping_cart_outlined,
          selectedIcon: Icons.add_shopping_cart_rounded,
          builder: (_) => const PurchasesScreen(),
        ),
        _NavDestinationSpec(
          label: 'العُهد والصرف',
          icon: Icons.local_shipping_outlined,
          selectedIcon: Icons.local_shipping_rounded,
          builder: (_) => const AdminDispatchScreen(),
        ),
        _NavDestinationSpec(
          label: 'العملاء',
          icon: Icons.people_outline_rounded,
          selectedIcon: Icons.people_rounded,
          builder: (_) => const CustomersScreen(),
        ),
      ];
    }

    return [
      _NavDestinationSpec(
        label: 'عهدتي',
        icon: Icons.inventory_outlined,
        selectedIcon: Icons.inventory_rounded,
        builder: (user) => RepCustodyScreen(user: user),
      ),
      _NavDestinationSpec(
        label: 'البيع والتحصيل',
        icon: Icons.point_of_sale_outlined,
        selectedIcon: Icons.point_of_sale_rounded,
        builder: (user) => SalesScreen(currentUser: user),
      ),
      _NavDestinationSpec(
        label: 'العملاء',
        icon: Icons.people_outline_rounded,
        selectedIcon: Icons.people_rounded,
        builder: (_) => const CustomersScreen(),
      ),
      _NavDestinationSpec(
        label: 'حركاتي',
        icon: Icons.history_rounded,
        selectedIcon: Icons.history_rounded,
        builder: (user) => RepActivityScreen(user: user),
      ),
    ];
  }

  Future<void> _handleScan(BuildContext context, WidgetRef ref) {
    return handleGlobalQuickScan(context, ref);
  }

  Future<void> _showRoleSwitcher(
    BuildContext context,
    WidgetRef ref,
    List<AppUser> users,
    AppUser currentUser,
  ) async {
    await showAdaptiveModal<void>(
      context: context,
      title: 'وضع المعاينة / تبديل الدور',
      builder: (modalContext) {
        final theme = Theme.of(modalContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'اختر الحساب للمعاينة الفورية لصلاحيات الإدارة أو المناديب:',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ...users.map((user) {
              final isSelected = user.id == currentUser.id;
              final isAdmin = user.role == UserRole.admin;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: isSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      ref.read(selectedUserIdProvider.notifier).state = user.id;
                      ref.read(activeTabIndexProvider.notifier).state = 0;
                      Navigator.of(modalContext).pop();
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? theme.colorScheme.primary
                              : theme.dividerColor,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: isAdmin
                                ? AppColors.primary.withValues(alpha: 0.14)
                                : AppColors.accent.withValues(alpha: 0.14),
                            foregroundColor:
                                isAdmin ? AppColors.primary : AppColors.accent,
                            child: Icon(
                              isAdmin
                                  ? Icons.admin_panel_settings_rounded
                                  : Icons.local_shipping_rounded,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.name,
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  '${user.role.arabicLabel} • ${user.phone}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (isSelected)
                            Icon(
                              Icons.check_circle_rounded,
                              color: theme.colorScheme.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(allUsersProvider);
    final currentUserAsync = ref.watch(currentUserProvider);

    return currentUserAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('خطأ في تهيئة قاعدة البيانات: $err'),
          ),
        ),
      ),
      data: (currentUser) {
        if (currentUser == null) {
          return const Scaffold(
            body: Center(child: Text('لا توجد حسابات نشطة')),
          );
        }

        final users = usersAsync.valueOrNull ?? [currentUser];
        final destinations = _destinationsForRole(currentUser.role);
        final rawIndex = ref.watch(activeTabIndexProvider);
        final activeIndex =
            rawIndex >= destinations.length ? 0 : rawIndex;

        final width = MediaQuery.sizeOf(context).width;
        final isMobile = width < 600;
        final isTablet = width >= 600 && width < 1024;
        final isDesktop = width >= 1024;

        final activeDestination = destinations[activeIndex];
        final activeBody = activeDestination.builder(currentUser);

        final appBar = AppBar(
          titleSpacing: 16,
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.lightBackground,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    AppAssets.splashLogo,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  isMobile
                      ? 'رصيد • ${activeDestination.label}'
                      : 'رصيد — ${activeDestination.label}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            if (isDesktop)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: FilledButton.icon(
                  onPressed: () => _handleScan(context, ref),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('فحص سريع'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () =>
                    _showRoleSwitcher(context, ref, users, currentUser),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: (currentUser.role == UserRole.admin
                              ? AppColors.primary
                              : AppColors.accent)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: (currentUser.role == UserRole.admin
                                ? AppColors.primary
                                : AppColors.accent)
                            .withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          currentUser.role == UserRole.admin
                              ? Icons.admin_panel_settings_rounded
                              : Icons.local_shipping_rounded,
                          size: 17,
                          color: currentUser.role == UserRole.admin
                              ? AppColors.primary
                              : AppColors.accent,
                        ),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isMobile ? 92 : 160,
                          ),
                          child: Text(
                            isMobile
                                ? currentUser.role.arabicLabel
                                : '${currentUser.role.arabicLabel}: ${currentUser.name}',
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.swap_horiz_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'الإعدادات',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 4),
          ],
        );

        if (isMobile) {
          return Scaffold(
            appBar: appBar,
            body: SafeArea(
              top: false,
              bottom: false,
              child: activeBody,
            ),
            floatingActionButton: FloatingActionButton(
              onPressed: () => _handleScan(context, ref),
              tooltip: 'مسح باركود',
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              child: const Icon(Icons.qr_code_scanner_rounded),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: NavigationBar(
                selectedIndex: activeIndex,
                onDestinationSelected: (index) {
                  ref.read(activeTabIndexProvider.notifier).state = index;
                },
                destinations: destinations
                    .map(
                      (d) => NavigationDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: d.label,
                      ),
                    )
                    .toList(),
              ),
            ),
          );
        }

        // Tablet (600 <= width < 1024) or Desktop (width >= 1024)
        return Scaffold(
          appBar: appBar,
          body: SafeArea(
            child: Row(
              children: [
                if (isTablet)
                  NavigationRail(
                    selectedIndex: activeIndex,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (index) {
                      ref.read(activeTabIndexProvider.notifier).state = index;
                    },
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 14),
                      child: FloatingActionButton(
                        elevation: 0,
                        onPressed: () => _handleScan(context, ref),
                        tooltip: 'مسح باركود',
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        child: const Icon(Icons.qr_code_scanner_rounded),
                      ),
                    ),
                    destinations: destinations
                        .map(
                          (d) => NavigationRailDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.selectedIcon),
                            label: Text(d.label),
                          ),
                        )
                        .toList(),
                  ),
                if (isDesktop)
                  _DesktopSidebar(
                    destinations: destinations,
                    selectedIndex: activeIndex,
                    currentUser: currentUser,
                    onSelect: (index) {
                      ref.read(activeTabIndexProvider.notifier).state = index;
                    },
                    onScan: () => _handleScan(context, ref),
                  ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: activeBody,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.currentUser,
    required this.onSelect,
    required this.onScan,
  });

  final List<_NavDestinationSpec> destinations;
  final int selectedIndex;
  final AppUser currentUser;
  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 248,
      color: theme.navigationRailTheme.backgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.dividerColor),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.lightBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      AppAssets.splashLogo,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'رصيد',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'إدارة المخزون والعُهد',
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onScan,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('مسح باركود سريع'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.separated(
              itemCount: destinations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final item = destinations[index];
                final selected = index == selectedIndex;
                return Material(
                  color: selected
                      ? theme.colorScheme.primary.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onSelect(index),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected ? item.selectedIcon : item.icon,
                              color: selected
                                  ? theme.colorScheme.primary
                                  : theme.textTheme.bodySmall?.color,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: theme.scaffoldBackgroundColor,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  currentUser.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'الصلاحية: ${currentUser.role.arabicLabel}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
