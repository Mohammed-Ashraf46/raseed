enum UserRole {
  admin('admin', 'الإدارة'),
  rep('rep', 'المندوب');

  const UserRole(this.dbValue, this.arabicLabel);

  final String dbValue;
  final String arabicLabel;

  static UserRole fromDb(String value) {
    return UserRole.values.firstWhere(
      (role) => role.dbValue == value,
      orElse: () => UserRole.rep,
    );
  }
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    required this.pin,
    required this.isActive,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final UserRole role;
  final String pin;
  final bool isActive;
  final DateTime createdAt;

  factory AppUser.fromMap(Map<String, Object?> map) {
    return AppUser(
      id: map['id'] as String,
      name: map['name'] as String,
      phone: (map['phone'] as String?) ?? '',
      role: UserRole.fromDb(map['role'] as String),
      pin: (map['pin'] as String?) ?? '',
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class Warehouse {
  const Warehouse({
    required this.id,
    required this.name,
    required this.type,
    this.ownerUserId,
  });

  final String id;
  final String name;
  final String type; // 'main' | 'rep'
  final String? ownerUserId;

  factory Warehouse.fromMap(Map<String, Object?> map) {
    return Warehouse(
      id: map['id'] as String,
      name: map['name'] as String,
      type: map['type'] as String,
      ownerUserId: map['owner_user_id'] as String?,
    );
  }
}

class Product {
  const Product({
    required this.id,
    required this.code,
    required this.name,
    required this.category,
    this.unitBarcode,
    this.cartonBarcode,
    required this.piecesPerCarton,
    required this.buyPrice,
    required this.sellPrice,
    required this.minStockPieces,
    required this.isActive,
    required this.createdAt,
  });

  final String id;
  final String code;
  final String name;
  final String category;
  final String? unitBarcode;
  final String? cartonBarcode;
  final int piecesPerCarton;
  final double buyPrice;
  final double sellPrice;
  final int minStockPieces;
  final bool isActive;
  final DateTime createdAt;

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as String,
      code: map['code'] as String,
      name: map['name'] as String,
      category: (map['category'] as String?) ?? 'عام',
      unitBarcode: map['unit_barcode'] as String?,
      cartonBarcode: map['carton_barcode'] as String?,
      piecesPerCarton: (map['pieces_per_carton'] as num).toInt(),
      buyPrice: (map['buy_price'] as num).toDouble(),
      sellPrice: (map['sell_price'] as num).toDouble(),
      minStockPieces: (map['min_stock_pieces'] as num).toInt(),
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class LowStockItem {
  const LowStockItem({
    required this.product,
    required this.mainQuantityPieces,
  });

  final Product product;
  final int mainQuantityPieces;
}

class WarehouseStockItem {
  const WarehouseStockItem({
    required this.product,
    required this.quantityPieces,
  });

  final Product product;
  final int quantityPieces;

  double get totalSellValue => quantityPieces * product.sellPrice;
}

class RepProductBalance {
  const RepProductBalance({
    required this.repUser,
    required this.warehouseId,
    required this.quantityPieces,
  });

  final AppUser repUser;
  final String warehouseId;
  final int quantityPieces;
}

class ProductWithStock {
  const ProductWithStock({
    required this.product,
    required this.mainStockPieces,
    required this.totalRepCustodyPieces,
    this.repBalances = const [],
  });

  final Product product;
  final int mainStockPieces;
  final int totalRepCustodyPieces;
  final List<RepProductBalance> repBalances;

  bool get isLowStock => mainStockPieces <= product.minStockPieces;
}

class BarcodeLookupResult {
  const BarcodeLookupResult({
    required this.details,
    required this.isCartonBarcode,
  });

  final ProductWithStock details;
  final bool isCartonBarcode;
}

class PurchaseInvoiceItemDetail {
  const PurchaseInvoiceItemDetail({
    required this.id,
    required this.invoiceId,
    required this.productId,
    required this.productName,
    required this.productCode,
    required this.piecesPerCarton,
    required this.qtyPieces,
    required this.unitCost,
    required this.inputUnit,
  });

  final String id;
  final String invoiceId;
  final String productId;
  final String productName;
  final String productCode;
  final int piecesPerCarton;
  final int qtyPieces;
  final double unitCost;
  final String inputUnit; // 'piece' | 'carton'

  double get lineSubtotal => qtyPieces * unitCost;
}

class PurchaseInvoiceSummary {
  const PurchaseInvoiceSummary({
    required this.id,
    required this.invoiceNo,
    required this.supplierName,
    required this.totalAmount,
    required this.createdByName,
    required this.notes,
    required this.createdAt,
    required this.items,
  });

  final String id;
  final String invoiceNo;
  final String supplierName;
  final double totalAmount;
  final String createdByName;
  final String notes;
  final DateTime createdAt;
  final List<PurchaseInvoiceItemDetail> items;
}

class NewPurchaseLineInput {
  const NewPurchaseLineInput({
    required this.productId,
    required this.qtyPieces,
    required this.unitCost,
    required this.inputUnit,
  });

  final String productId;
  final int qtyPieces;
  final double unitCost;
  final String inputUnit;
}

class RepCustodySummary {
  const RepCustodySummary({
    required this.repUser,
    required this.warehouseId,
    required this.totalPieces,
    required this.totalValue,
    required this.distinctProducts,
    required this.pendingVouchersCount,
  });

  final AppUser repUser;
  final String warehouseId;
  final int totalPieces;
  final double totalValue;
  final int distinctProducts;
  final int pendingVouchersCount;
}

class CustomerBalanceSummary {
  const CustomerBalanceSummary({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.totalInvoiced,
    required this.totalPaid,
    required this.totalReturned,
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final double totalInvoiced;
  final double totalPaid;
  final double totalReturned;

  double get balanceDue {
    final diff = totalInvoiced - totalPaid - totalReturned;
    return diff > 0 ? diff : 0;
  }
}

class RecentMovementItem {
  const RecentMovementItem({
    required this.id,
    required this.productName,
    required this.warehouseName,
    required this.movementType,
    required this.qtyPieces,
    required this.piecesPerCarton,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String productName;
  final String warehouseName;
  final String movementType;
  final int qtyPieces;
  final int piecesPerCarton;
  final String notes;
  final DateTime createdAt;

  String get movementLabel {
    switch (movementType) {
      case 'purchase':
        return 'توريد مشتريات';
      case 'dispatch_out':
        return 'صرف عهدة (من الرئيسي)';
      case 'dispatch_in':
        return 'استلام عهدة مندوب';
      case 'rep_return_out':
        return 'مرتجع عهدة (من المندوب)';
      case 'rep_return_in':
        return 'استلام مرتجع للمخزن';
      case 'sale':
        return 'فاتورة بيع';
      case 'adjustment':
        return 'تسوية جردية';
      default:
        return movementType;
    }
  }
}

class RecentPaymentItem {
  const RecentPaymentItem({
    required this.id,
    required this.customerName,
    required this.collectorName,
    required this.amount,
    required this.paymentMethod,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String customerName;
  final String collectorName;
  final double amount;
  final String? paymentMethod;
  final String notes;
  final DateTime createdAt;

  String get methodLabel => paymentMethodLabel(paymentMethod);
}

String paymentMethodLabel(String? method) {
  switch (method) {
    case 'cash':
      return 'كاش';
    case 'transfer':
      return 'تحويل بنكي';
    case 'wallet':
      return 'محفظة إلكترونية';
    default:
      return 'نقدي';
  }
}

class DashboardSummary {
  const DashboardSummary({
    required this.totalProductsCount,
    required this.lowStockCount,
    required this.totalRepCustodyPieces,
    required this.totalRepCustodyValue,
    required this.totalCustomerReceivables,
    required this.mainStockTotalPieces,
    required this.mainStockTotalValue,
    required this.lowStockItems,
    required this.repCustodies,
    required this.customerBalances,
    required this.recentMovements,
    this.recentPayments = const [],
  });

  final int totalProductsCount;
  final int lowStockCount;
  final int totalRepCustodyPieces;
  final double totalRepCustodyValue;
  final double totalCustomerReceivables;
  final int mainStockTotalPieces;
  final double mainStockTotalValue;
  final List<LowStockItem> lowStockItems;
  final List<RepCustodySummary> repCustodies;
  final List<CustomerBalanceSummary> customerBalances;
  final List<RecentMovementItem> recentMovements;
  final List<RecentPaymentItem> recentPayments;
}

class DispatchVoucherItemDetail {
  const DispatchVoucherItemDetail({
    required this.id,
    required this.voucherId,
    required this.productId,
    required this.productName,
    required this.productCode,
    required this.piecesPerCarton,
    required this.qtyPieces,
  });

  final String id;
  final String voucherId;
  final String productId;
  final String productName;
  final String productCode;
  final int piecesPerCarton;
  final int qtyPieces;
}

class DispatchVoucherSummary {
  const DispatchVoucherSummary({
    required this.id,
    required this.voucherNo,
    required this.repUserId,
    required this.repName,
    required this.repWarehouseId,
    required this.voucherType,
    required this.status,
    required this.createdByName,
    this.confirmedAt,
    required this.notes,
    required this.createdAt,
    required this.items,
  });

  final String id;
  final String voucherNo;
  final String repUserId;
  final String repName;
  final String repWarehouseId;
  final String voucherType; // 'dispatch' | 'return'
  final String status; // 'pending' | 'confirmed'
  final String createdByName;
  final DateTime? confirmedAt;
  final String notes;
  final DateTime createdAt;
  final List<DispatchVoucherItemDetail> items;

  int get totalPieces =>
      items.fold<int>(0, (sum, item) => sum + item.qtyPieces);
}

class RepCustodyBreakdownItem {
  const RepCustodyBreakdownItem({
    required this.product,
    required this.dispatchedPieces,
    required this.soldPieces,
    required this.returnedPieces,
    required this.remainingPieces,
  });

  final Product product;
  final int dispatchedPieces;
  final int soldPieces;
  final int returnedPieces;
  final int remainingPieces;
}

class NewDispatchLineInput {
  const NewDispatchLineInput({
    required this.productId,
    required this.qtyPieces,
  });

  final String productId;
  final int qtyPieces;
}

class NewSaleLineInput {
  const NewSaleLineInput({
    required this.productId,
    required this.qtyPieces,
    required this.unitPrice,
  });

  final String productId;
  final int qtyPieces;
  final double unitPrice;
}

class SalesInvoiceItemDetail {
  const SalesInvoiceItemDetail({
    required this.id,
    required this.invoiceId,
    required this.productId,
    required this.productName,
    required this.piecesPerCarton,
    required this.qtyPieces,
    required this.unitPrice,
  });

  final String id;
  final String invoiceId;
  final String productId;
  final String productName;
  final int piecesPerCarton;
  final int qtyPieces;
  final double unitPrice;

  double get lineTotal => qtyPieces * unitPrice;
}

class SalesInvoiceSummary {
  const SalesInvoiceSummary({
    required this.id,
    required this.invoiceNo,
    required this.customerId,
    required this.customerName,
    required this.warehouseId,
    required this.warehouseName,
    required this.createdByName,
    required this.totalAmount,
    required this.paidAmount,
    required this.notes,
    required this.createdAt,
    required this.items,
  });

  final String id;
  final String invoiceNo;
  final String customerId;
  final String customerName;
  final String warehouseId;
  final String warehouseName;
  final String createdByName;
  final double totalAmount;
  final double paidAmount;
  final String notes;
  final DateTime createdAt;
  final List<SalesInvoiceItemDetail> items;

  double get remainingDue {
    final diff = totalAmount - paidAmount;
    return diff > 0 ? diff : 0;
  }
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final String notes;
  final DateTime createdAt;

  factory Customer.fromMap(Map<String, Object?> map) {
    return Customer(
      id: map['id'] as String,
      name: map['name'] as String,
      phone: (map['phone'] as String?) ?? '',
      address: (map['address'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class CustomerLedgerStatementEntry {
  const CustomerLedgerStatementEntry({
    required this.id,
    required this.customerId,
    required this.entryType,
    required this.amount,
    this.paymentMethod,
    this.refId,
    this.invoiceNo,
    required this.collectedByUserId,
    required this.collectorName,
    required this.notes,
    required this.createdAt,
    required this.runningBalance,
  });

  final String id;
  final String customerId;
  final String entryType; // 'invoice' | 'payment' | 'return'
  final double amount;
  final String? paymentMethod;
  final String? refId;
  final String? invoiceNo;
  final String collectedByUserId;
  final String collectorName;
  final String notes;
  final DateTime createdAt;
  final double runningBalance;
}

class CustomerStatement {
  const CustomerStatement({
    required this.customer,
    required this.summary,
    required this.entries,
  });

  final Customer customer;
  final CustomerBalanceSummary summary;
  final List<CustomerLedgerStatementEntry> entries;
}

class RepActivitySummary {
  const RepActivitySummary({
    required this.todaySalesCount,
    required this.todaySalesTotal,
    required this.todayCollectedTotal,
    required this.todayCashCollected,
    required this.todayTransferCollected,
    required this.todayWalletCollected,
    required this.todayCollections,
    required this.recentSales,
    required this.recentVouchers,
  });

  final int todaySalesCount;
  final double todaySalesTotal;
  final double todayCollectedTotal;
  final double todayCashCollected;
  final double todayTransferCollected;
  final double todayWalletCollected;
  final List<RecentPaymentItem> todayCollections;
  final List<SalesInvoiceSummary> recentSales;
  final List<DispatchVoucherSummary> recentVouchers;
}
