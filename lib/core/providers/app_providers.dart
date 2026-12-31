import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/models/app_models.dart';
import '../../data/repositories/local_raseed_repository.dart';
import '../../data/repositories/raseed_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase.instance;
});

final raseedRepositoryProvider = Provider<RaseedRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return LocalRaseedRepository(db);
});

final themeModeProvider = StateProvider<ThemeMode>((ref) {
  return ThemeMode.light;
});

final allUsersProvider = FutureProvider<List<AppUser>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getUsers();
});

/// Holds the currently selected user ID for instant role preview switching.
/// `null` resolves to the first admin user in `allUsersProvider`.
final selectedUserIdProvider = StateProvider<String?>((ref) => null);

final currentUserProvider = Provider<AsyncValue<AppUser?>>((ref) {
  final usersAsync = ref.watch(allUsersProvider);
  final selectedId = ref.watch(selectedUserIdProvider);

  return usersAsync.whenData((users) {
    if (users.isEmpty) return null;
    if (selectedId != null) {
      for (final user in users) {
        if (user.id == selectedId) return user;
      }
    }
    return users.firstWhere(
      (u) => u.role == UserRole.admin,
      orElse: () => users.first,
    );
  });
});

final activeTabIndexProvider = StateProvider<int>((ref) => 0);

final dashboardSummaryProvider = FutureProvider<DashboardSummary>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getDashboardSummary();
});

final repCustodyStockProvider =
    FutureProvider.family<List<WarehouseStockItem>, String>((ref, userId) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getRepCustodyStock(userId);
});

final productsWithStockProvider =
    FutureProvider<List<ProductWithStock>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getProductsWithStock();
});

final purchaseInvoicesProvider =
    FutureProvider<List<PurchaseInvoiceSummary>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getPurchaseInvoices();
});

final dispatchVouchersProvider =
    FutureProvider<List<DispatchVoucherSummary>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getDispatchVouchers();
});

final pendingRepVouchersProvider =
    FutureProvider.family<List<DispatchVoucherSummary>, String>(
        (ref, repUserId) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getDispatchVouchers(repUserId: repUserId, status: 'pending');
});

final repCustodyBreakdownProvider =
    FutureProvider.family<List<RepCustodyBreakdownItem>, String>(
        (ref, repUserId) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getRepCustodyBreakdown(repUserId);
});

final salesInvoicesProvider =
    FutureProvider.family<List<SalesInvoiceSummary>, String?>(
        (ref, createdByUserId) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getSalesInvoices(createdByUserId: createdByUserId);
});

final customerBalancesProvider =
    FutureProvider<List<CustomerBalanceSummary>>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getCustomerBalances();
});

final customerStatementProvider =
    FutureProvider.family<CustomerStatement, String>((ref, customerId) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getCustomerStatement(customerId);
});

final repActivityProvider =
    FutureProvider.family<RepActivitySummary, String>((ref, repUserId) async {
  final db = ref.watch(appDatabaseProvider);
  return db.getRepActivitySummary(repUserId);
});

void invalidateAllOperationalProviders(WidgetRef ref) {
  ref.invalidate(dashboardSummaryProvider);
  ref.invalidate(productsWithStockProvider);
  ref.invalidate(purchaseInvoicesProvider);
  ref.invalidate(dispatchVouchersProvider);
  ref.invalidate(customerBalancesProvider);
  ref.invalidate(salesInvoicesProvider);
  ref.invalidate(repCustodyStockProvider);
  ref.invalidate(pendingRepVouchersProvider);
  ref.invalidate(repCustodyBreakdownProvider);
  ref.invalidate(repActivityProvider);
}
