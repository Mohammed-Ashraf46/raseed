import '../models/app_models.dart';

/// Abstraction layer decoupling UI & state providers from the underlying
/// storage engine (local SQLite now, or Supabase / Turso sync in Phase 5).
abstract class RaseedRepository {
  Future<List<AppUser>> getUsers({bool activeOnly = true});
  Future<AppUser> upsertRepUser({
    String? id,
    required String name,
    required String phone,
    String pin = '0000',
    bool isActive = true,
  });

  Future<DashboardSummary> getDashboardSummary();

  Future<List<ProductWithStock>> getProductsWithStock();
  Future<ProductWithStock?> getProductDetailsById(String productId);
  Future<BarcodeLookupResult?> findProductByBarcodeOrCode(String rawInput);
  Future<String> getNextProductCode();
  Future<Product> upsertProduct({
    String? id,
    required String code,
    required String name,
    required String category,
    String? unitBarcode,
    String? cartonBarcode,
    required int piecesPerCarton,
    required double buyPrice,
    required double sellPrice,
    required int minStockPieces,
  });
  Future<int> applyStockAdjustment({
    required String productId,
    required int actualMainPieces,
    required String createdBy,
    String? notes,
  });

  Future<String> getNextPurchaseInvoiceNo();
  Future<List<PurchaseInvoiceSummary>> getPurchaseInvoices();
  Future<String> createPurchaseInvoice({
    required String invoiceNo,
    required String supplierName,
    required String createdBy,
    String? notes,
    required List<NewPurchaseLineInput> items,
  });

  Future<String> getNextDispatchVoucherNo({required String voucherType});
  Future<List<DispatchVoucherSummary>> getDispatchVouchers({
    String? repUserId,
    String? status,
  });
  Future<List<RepCustodyBreakdownItem>> getRepCustodyBreakdown(String repUserId);
  Future<List<WarehouseStockItem>> getRepCustodyStock(String userId);
  Future<String> createDispatchVoucher({
    required String voucherNo,
    required String repUserId,
    required String createdBy,
    String? notes,
    required List<NewDispatchLineInput> items,
  });
  Future<void> confirmDispatchVoucher({
    required String voucherId,
    required String repUserId,
  });
  Future<String> createRepReturnVoucher({
    required String voucherNo,
    required String repUserId,
    required String createdBy,
    String? notes,
    required List<NewDispatchLineInput> items,
  });

  Future<String> getNextSalesInvoiceNo();
  Future<List<SalesInvoiceSummary>> getSalesInvoices({
    String? createdByUserId,
    int limit = 50,
  });
  Future<String> createSalesInvoice({
    required String invoiceNo,
    required String customerId,
    required String warehouseId,
    required String createdBy,
    required double paidAmount,
    String paymentMethod = 'cash',
    String? notes,
    required List<NewSaleLineInput> items,
  });

  Future<List<CustomerBalanceSummary>> getCustomerBalances();
  Future<Customer> upsertCustomer({
    String? id,
    required String name,
    String? phone,
    String? address,
    String? notes,
  });
  Future<CustomerStatement> getCustomerStatement(String customerId);
  Future<String> recordCustomerPayment({
    required String customerId,
    required double amount,
    required String paymentMethod,
    required String collectedByUserId,
    DateTime? date,
    String? notes,
  });

  Future<RepActivitySummary> getRepActivitySummary(String repUserId);
}

/// Optional sync contract for Phase 5 cloud providers (Supabase / Turso).
abstract class CloudSyncAdapter {
  Future<void> pushPendingChanges();
  Future<void> pullRemoteChanges();
  Future<DateTime?> getLastSyncTime();
}
