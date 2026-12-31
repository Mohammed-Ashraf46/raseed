import '../db/app_database.dart';
import '../models/app_models.dart';
import 'raseed_repository.dart';

class LocalRaseedRepository implements RaseedRepository {
  LocalRaseedRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<AppUser>> getUsers({bool activeOnly = true}) =>
      _db.getUsers(activeOnly: activeOnly);

  @override
  Future<AppUser> upsertRepUser({
    String? id,
    required String name,
    required String phone,
    String pin = '0000',
    bool isActive = true,
  }) =>
      _db.upsertRepUser(
        id: id,
        name: name,
        phone: phone,
        pin: pin,
        isActive: isActive,
      );

  @override
  Future<DashboardSummary> getDashboardSummary() => _db.getDashboardSummary();

  @override
  Future<List<ProductWithStock>> getProductsWithStock() =>
      _db.getProductsWithStock();

  @override
  Future<ProductWithStock?> getProductDetailsById(String productId) =>
      _db.getProductDetailsById(productId);

  @override
  Future<BarcodeLookupResult?> findProductByBarcodeOrCode(String rawInput) =>
      _db.findProductByBarcodeOrCode(rawInput);

  @override
  Future<String> getNextProductCode() => _db.getNextProductCode();

  @override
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
  }) =>
      _db.upsertProduct(
        id: id,
        code: code,
        name: name,
        category: category,
        unitBarcode: unitBarcode,
        cartonBarcode: cartonBarcode,
        piecesPerCarton: piecesPerCarton,
        buyPrice: buyPrice,
        sellPrice: sellPrice,
        minStockPieces: minStockPieces,
      );

  @override
  Future<int> applyStockAdjustment({
    required String productId,
    required int actualMainPieces,
    required String createdBy,
    String? notes,
  }) =>
      _db.applyStockAdjustment(
        productId: productId,
        actualMainPieces: actualMainPieces,
        createdBy: createdBy,
        notes: notes,
      );

  @override
  Future<String> getNextPurchaseInvoiceNo() => _db.getNextPurchaseInvoiceNo();

  @override
  Future<List<PurchaseInvoiceSummary>> getPurchaseInvoices() =>
      _db.getPurchaseInvoices();

  @override
  Future<String> createPurchaseInvoice({
    required String invoiceNo,
    required String supplierName,
    required String createdBy,
    String? notes,
    required List<NewPurchaseLineInput> items,
  }) =>
      _db.createPurchaseInvoice(
        invoiceNo: invoiceNo,
        supplierName: supplierName,
        createdBy: createdBy,
        notes: notes,
        items: items,
      );

  @override
  Future<String> getNextDispatchVoucherNo({required String voucherType}) =>
      _db.getNextDispatchVoucherNo(voucherType: voucherType);

  @override
  Future<List<DispatchVoucherSummary>> getDispatchVouchers({
    String? repUserId,
    String? status,
  }) =>
      _db.getDispatchVouchers(repUserId: repUserId, status: status);

  @override
  Future<List<RepCustodyBreakdownItem>> getRepCustodyBreakdown(
          String repUserId) =>
      _db.getRepCustodyBreakdown(repUserId);

  @override
  Future<List<WarehouseStockItem>> getRepCustodyStock(String userId) =>
      _db.getRepCustodyStock(userId);

  @override
  Future<String> createDispatchVoucher({
    required String voucherNo,
    required String repUserId,
    required String createdBy,
    String? notes,
    required List<NewDispatchLineInput> items,
  }) =>
      _db.createDispatchVoucher(
        voucherNo: voucherNo,
        repUserId: repUserId,
        createdBy: createdBy,
        notes: notes,
        items: items,
      );

  @override
  Future<void> confirmDispatchVoucher({
    required String voucherId,
    required String repUserId,
  }) =>
      _db.confirmDispatchVoucher(voucherId: voucherId, repUserId: repUserId);

  @override
  Future<String> createRepReturnVoucher({
    required String voucherNo,
    required String repUserId,
    required String createdBy,
    String? notes,
    required List<NewDispatchLineInput> items,
  }) =>
      _db.createRepReturnVoucher(
        voucherNo: voucherNo,
        repUserId: repUserId,
        createdBy: createdBy,
        notes: notes,
        items: items,
      );

  @override
  Future<String> getNextSalesInvoiceNo() => _db.getNextSalesInvoiceNo();

  @override
  Future<List<SalesInvoiceSummary>> getSalesInvoices({
    String? createdByUserId,
    int limit = 50,
  }) =>
      _db.getSalesInvoices(createdByUserId: createdByUserId, limit: limit);

  @override
  Future<String> createSalesInvoice({
    required String invoiceNo,
    required String customerId,
    required String warehouseId,
    required String createdBy,
    required double paidAmount,
    String paymentMethod = 'cash',
    String? notes,
    required List<NewSaleLineInput> items,
  }) =>
      _db.createSalesInvoice(
        invoiceNo: invoiceNo,
        customerId: customerId,
        warehouseId: warehouseId,
        createdBy: createdBy,
        paidAmount: paidAmount,
        paymentMethod: paymentMethod,
        notes: notes,
        items: items,
      );

  @override
  Future<List<CustomerBalanceSummary>> getCustomerBalances() =>
      _db.getCustomerBalances();

  @override
  Future<Customer> upsertCustomer({
    String? id,
    required String name,
    String? phone,
    String? address,
    String? notes,
  }) =>
      _db.upsertCustomer(
        id: id,
        name: name,
        phone: phone,
        address: address,
        notes: notes,
      );

  @override
  Future<CustomerStatement> getCustomerStatement(String customerId) =>
      _db.getCustomerStatement(customerId);

  @override
  Future<String> recordCustomerPayment({
    required String customerId,
    required double amount,
    required String paymentMethod,
    required String collectedByUserId,
    DateTime? date,
    String? notes,
  }) =>
      _db.recordCustomerPayment(
        customerId: customerId,
        amount: amount,
        paymentMethod: paymentMethod,
        collectedByUserId: collectedByUserId,
        date: date,
        notes: notes,
      );

  @override
  Future<RepActivitySummary> getRepActivitySummary(String repUserId) =>
      _db.getRepActivitySummary(repUserId);
}
