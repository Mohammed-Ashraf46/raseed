import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../models/app_models.dart';

class AppDatabase {
  AppDatabase._({this.customPath, this.customFactory});

  static final AppDatabase instance = AppDatabase._();

  /// Creates a dedicated database instance for testing (e.g. `:memory:`).
  factory AppDatabase.forTesting({
    String path = ':memory:',
    DatabaseFactory? factory,
  }) {
    return AppDatabase._(customPath: path, customFactory: factory);
  }

  static const int _schemaVersion = 1;
  static const String _dbFileName = 'raseed_v1.db';
  static const Uuid _uuid = Uuid();
  static bool _ffiInitialized = false;

  final String? customPath;
  final DatabaseFactory? customFactory;
  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }
    _db = await _initDatabase();
    return _db!;
  }

  static void ensurePlatformFactoryInitialized() {
    if (_ffiInitialized) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    _ffiInitialized = true;
  }

  Future<Database> _initDatabase() async {
    if (customFactory == null) {
      ensurePlatformFactoryInitialized();
    }

    final String dbPath;
    if (customPath != null) {
      dbPath = customPath!;
    } else {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      dbPath = p.join(dir.path, _dbFileName);
    }

    final factory = customFactory ?? databaseFactory;
    final db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: _onCreate,
      ),
    );

    await _ensureDemoDataSeeded(db);
    return db;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.transaction((txn) async {
      await txn.execute('''
        CREATE TABLE users (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          phone TEXT,
          role TEXT NOT NULL CHECK (role IN ('admin', 'rep')),
          pin TEXT NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL
        );
      ''');

      await txn.execute('''
        CREATE TABLE warehouses (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          type TEXT NOT NULL CHECK (type IN ('main', 'rep')),
          owner_user_id TEXT NULL,
          FOREIGN KEY (owner_user_id) REFERENCES users (id) ON DELETE SET NULL
        );
      ''');

      await txn.execute('''
        CREATE TABLE products (
          id TEXT PRIMARY KEY,
          code TEXT NOT NULL UNIQUE,
          name TEXT NOT NULL,
          category TEXT NOT NULL,
          unit_barcode TEXT NULL,
          carton_barcode TEXT NULL,
          pieces_per_carton INTEGER NOT NULL CHECK (pieces_per_carton >= 1),
          buy_price REAL NOT NULL DEFAULT 0,
          sell_price REAL NOT NULL DEFAULT 0,
          min_stock_pieces INTEGER NOT NULL DEFAULT 0,
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL
        );
      ''');

      await txn.execute('''
        CREATE TABLE stock_balances (
          warehouse_id TEXT NOT NULL,
          product_id TEXT NOT NULL,
          quantity_pieces INTEGER NOT NULL DEFAULT 0,
          PRIMARY KEY (warehouse_id, product_id),
          FOREIGN KEY (warehouse_id) REFERENCES warehouses (id) ON DELETE CASCADE,
          FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
        );
      ''');

      await txn.execute('''
        CREATE TABLE stock_movements (
          id TEXT PRIMARY KEY,
          warehouse_id TEXT NOT NULL,
          product_id TEXT NOT NULL,
          movement_type TEXT NOT NULL CHECK (
            movement_type IN (
              'purchase',
              'dispatch_out',
              'dispatch_in',
              'rep_return_out',
              'rep_return_in',
              'sale',
              'adjustment'
            )
          ),
          qty_pieces INTEGER NOT NULL,
          ref_id TEXT NULL,
          created_by TEXT NOT NULL,
          notes TEXT NULL,
          created_at TEXT NOT NULL,
          FOREIGN KEY (warehouse_id) REFERENCES warehouses (id) ON DELETE CASCADE,
          FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE,
          FOREIGN KEY (created_by) REFERENCES users (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE purchase_invoices (
          id TEXT PRIMARY KEY,
          invoice_no TEXT NOT NULL UNIQUE,
          supplier_name TEXT NOT NULL,
          total_amount REAL NOT NULL DEFAULT 0,
          created_by TEXT NOT NULL,
          notes TEXT NULL,
          created_at TEXT NOT NULL,
          FOREIGN KEY (created_by) REFERENCES users (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE purchase_items (
          id TEXT PRIMARY KEY,
          invoice_id TEXT NOT NULL,
          product_id TEXT NOT NULL,
          qty_pieces INTEGER NOT NULL,
          unit_cost REAL NOT NULL,
          input_unit TEXT NOT NULL CHECK (input_unit IN ('piece', 'carton')),
          FOREIGN KEY (invoice_id) REFERENCES purchase_invoices (id) ON DELETE CASCADE,
          FOREIGN KEY (product_id) REFERENCES products (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE dispatch_vouchers (
          id TEXT PRIMARY KEY,
          voucher_no TEXT NOT NULL UNIQUE,
          rep_user_id TEXT NOT NULL,
          rep_warehouse_id TEXT NOT NULL,
          voucher_type TEXT NOT NULL CHECK (voucher_type IN ('dispatch', 'return')),
          status TEXT NOT NULL CHECK (status IN ('pending', 'confirmed')),
          created_by TEXT NOT NULL,
          confirmed_at TEXT NULL,
          notes TEXT NULL,
          created_at TEXT NOT NULL,
          FOREIGN KEY (rep_user_id) REFERENCES users (id),
          FOREIGN KEY (rep_warehouse_id) REFERENCES warehouses (id),
          FOREIGN KEY (created_by) REFERENCES users (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE dispatch_items (
          id TEXT PRIMARY KEY,
          voucher_id TEXT NOT NULL,
          product_id TEXT NOT NULL,
          qty_pieces INTEGER NOT NULL,
          FOREIGN KEY (voucher_id) REFERENCES dispatch_vouchers (id) ON DELETE CASCADE,
          FOREIGN KEY (product_id) REFERENCES products (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE customers (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          phone TEXT NULL,
          address TEXT NULL,
          notes TEXT NULL,
          created_at TEXT NOT NULL
        );
      ''');

      await txn.execute('''
        CREATE TABLE sales_invoices (
          id TEXT PRIMARY KEY,
          invoice_no TEXT NOT NULL UNIQUE,
          customer_id TEXT NOT NULL,
          warehouse_id TEXT NOT NULL,
          created_by TEXT NOT NULL,
          total_amount REAL NOT NULL DEFAULT 0,
          paid_amount REAL NOT NULL DEFAULT 0,
          notes TEXT NULL,
          created_at TEXT NOT NULL,
          FOREIGN KEY (customer_id) REFERENCES customers (id),
          FOREIGN KEY (warehouse_id) REFERENCES warehouses (id),
          FOREIGN KEY (created_by) REFERENCES users (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE sales_items (
          id TEXT PRIMARY KEY,
          invoice_id TEXT NOT NULL,
          product_id TEXT NOT NULL,
          qty_pieces INTEGER NOT NULL,
          unit_price REAL NOT NULL,
          FOREIGN KEY (invoice_id) REFERENCES sales_invoices (id) ON DELETE CASCADE,
          FOREIGN KEY (product_id) REFERENCES products (id)
        );
      ''');

      await txn.execute('''
        CREATE TABLE customer_ledger (
          id TEXT PRIMARY KEY,
          customer_id TEXT NOT NULL,
          entry_type TEXT NOT NULL CHECK (entry_type IN ('invoice', 'payment', 'return')),
          amount REAL NOT NULL CHECK (amount >= 0),
          payment_method TEXT NULL CHECK (payment_method IN ('cash', 'transfer', 'wallet') OR payment_method IS NULL),
          ref_id TEXT NULL,
          collected_by_user_id TEXT NOT NULL,
          notes TEXT NULL,
          created_at TEXT NOT NULL,
          FOREIGN KEY (customer_id) REFERENCES customers (id) ON DELETE CASCADE,
          FOREIGN KEY (collected_by_user_id) REFERENCES users (id)
        );
      ''');

      await txn.execute(
        'CREATE INDEX idx_warehouses_type ON warehouses (type, owner_user_id);',
      );
      await txn.execute(
        'CREATE INDEX idx_products_barcodes ON products (unit_barcode, carton_barcode);',
      );
      await txn.execute(
        'CREATE INDEX idx_movements_created ON stock_movements (created_at DESC);',
      );
      await txn.execute(
        'CREATE INDEX idx_ledger_customer ON customer_ledger (customer_id, created_at DESC);',
      );
      await txn.execute(
        'CREATE INDEX idx_dispatch_rep ON dispatch_vouchers (rep_user_id, status);',
      );
    });
  }

  Future<void> _ensureDemoDataSeeded(Database db) async {
    final existingUsers = await db.query('users', limit: 1);
    if (existingUsers.isNotEmpty) return;

    final now = DateTime.now();
    String isoAgo(Duration delta) => now.subtract(delta).toIso8601String();

    await db.transaction((txn) async {
      // 1. Users (1 Admin, 2 Reps)
      final adminId = _uuid.v4();
      final rep1Id = _uuid.v4();
      final rep2Id = _uuid.v4();

      await txn.insert('users', {
        'id': adminId,
        'name': 'أحمد المنصور',
        'phone': '01012345678',
        'role': 'admin',
        'pin': '1234',
        'is_active': 1,
        'created_at': isoAgo(const Duration(days: 30)),
      });

      await txn.insert('users', {
        'id': rep1Id,
        'name': 'خالد العتيبي',
        'phone': '01098765432',
        'role': 'rep',
        'pin': '1111',
        'is_active': 1,
        'created_at': isoAgo(const Duration(days: 28)),
      });

      await txn.insert('users', {
        'id': rep2Id,
        'name': 'محمود السعيد',
        'phone': '01122334455',
        'role': 'rep',
        'pin': '2222',
        'is_active': 1,
        'created_at': isoAgo(const Duration(days: 25)),
      });

      // 2. Warehouses (Default Main + 2 Rep Sub-warehouses)
      final mainWarehouseId = _uuid.v4();
      final rep1WarehouseId = _uuid.v4();
      final rep2WarehouseId = _uuid.v4();

      await txn.insert('warehouses', {
        'id': mainWarehouseId,
        'name': 'المخزن الرئيسي',
        'type': 'main',
        'owner_user_id': null,
      });

      await txn.insert('warehouses', {
        'id': rep1WarehouseId,
        'name': 'عهدة: خالد العتيبي',
        'type': 'rep',
        'owner_user_id': rep1Id,
      });

      await txn.insert('warehouses', {
        'id': rep2WarehouseId,
        'name': 'عهدة: محمود السعيد',
        'type': 'rep',
        'owner_user_id': rep2Id,
      });

      // 3. 8 Sample Products with barcodes & carton sizes
      final seedProducts = <Map<String, Object?>>[
        {
          'id': _uuid.v4(),
          'code': 'PRD-101',
          'name': 'زيت ذرة نقي 1 لتر',
          'category': 'زيوت وسمن',
          'unit_barcode': '6221001001011',
          'carton_barcode': '6221001001019',
          'pieces_per_carton': 12,
          'buy_price': 68.0,
          'sell_price': 76.0,
          'min_stock_pieces': 36,
          'initial_main_pieces': 120,
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-102',
          'name': 'أرز مصري فاخر 1 كجم',
          'category': 'بقوليات وحبوب',
          'unit_barcode': '6221001001028',
          'carton_barcode': '6221001001026',
          'pieces_per_carton': 20,
          'buy_price': 31.0,
          'sell_price': 36.0,
          'min_stock_pieces': 60,
          'initial_main_pieces': 220,
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-103',
          'name': 'شاي ناعم 250 جم',
          'category': 'مشروبات',
          'unit_barcode': '6221001001035',
          'carton_barcode': '6221001001033',
          'pieces_per_carton': 24,
          'buy_price': 48.0,
          'sell_price': 55.0,
          'min_stock_pieces': 48,
          'initial_main_pieces': 30, // Low stock alert!
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-104',
          'name': 'مكرونة فرن 400 جم',
          'category': 'مكرونة',
          'unit_barcode': '6221001001042',
          'carton_barcode': '6221001001040',
          'pieces_per_carton': 20,
          'buy_price': 13.5,
          'sell_price': 16.5,
          'min_stock_pieces': 60,
          'initial_main_pieces': 180,
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-105',
          'name': 'صلصة طماطم برطمان 300 جم',
          'category': 'معلبات',
          'unit_barcode': '6221001001059',
          'carton_barcode': '6221001001057',
          'pieces_per_carton': 12,
          'buy_price': 21.0,
          'sell_price': 25.0,
          'min_stock_pieces': 48,
          'initial_main_pieces': 96,
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-106',
          'name': 'حليب كامل الدسم 1 لتر',
          'category': 'ألبان',
          'unit_barcode': '6221001001066',
          'carton_barcode': '6221001001064',
          'pieces_per_carton': 12,
          'buy_price': 38.0,
          'sell_price': 44.0,
          'min_stock_pieces': 48,
          'initial_main_pieces': 22, // Low stock alert!
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-107',
          'name': 'تونة قطع سهلة الفتح 185 جم',
          'category': 'معلبات',
          'unit_barcode': '6221001001073',
          'carton_barcode': '6221001001071',
          'pieces_per_carton': 24,
          'buy_price': 42.0,
          'sell_price': 49.0,
          'min_stock_pieces': 48,
          'initial_main_pieces': 144,
        },
        {
          'id': _uuid.v4(),
          'code': 'PRD-108',
          'name': 'سمن نباتي 700 جم',
          'category': 'زيوت وسمن',
          'unit_barcode': '6221001001080',
          'carton_barcode': '6221001001088',
          'pieces_per_carton': 12,
          'buy_price': 59.0,
          'sell_price': 67.0,
          'min_stock_pieces': 24,
          'initial_main_pieces': 84,
        },
      ];

      final purchaseId = _uuid.v4();
      double purchaseTotal = 0;

      for (final prod in seedProducts) {
        final qty = prod['initial_main_pieces'] as int;
        final buyPrice = prod['buy_price'] as double;
        purchaseTotal += qty * buyPrice;

        await txn.insert('products', {
          'id': prod['id'],
          'code': prod['code'],
          'name': prod['name'],
          'category': prod['category'],
          'unit_barcode': prod['unit_barcode'],
          'carton_barcode': prod['carton_barcode'],
          'pieces_per_carton': prod['pieces_per_carton'],
          'buy_price': buyPrice,
          'sell_price': prod['sell_price'],
          'min_stock_pieces': prod['min_stock_pieces'],
          'is_active': 1,
          'created_at': isoAgo(const Duration(days: 20)),
        });
      }

      // 4. Initial purchase invoice + stock balances in main warehouse
      await txn.insert('purchase_invoices', {
        'id': purchaseId,
        'invoice_no': 'PUR-2026-001',
        'supplier_name': 'شركة النيل للتوريدات الغذائية',
        'total_amount': purchaseTotal,
        'created_by': adminId,
        'notes': 'رصيد افتتاحي للمخزن الرئيسي',
        'created_at': isoAgo(const Duration(days: 14)),
      });

      for (final prod in seedProducts) {
        final prodId = prod['id'] as String;
        final qty = prod['initial_main_pieces'] as int;
        final buyPrice = prod['buy_price'] as double;

        await txn.insert('purchase_items', {
          'id': _uuid.v4(),
          'invoice_id': purchaseId,
          'product_id': prodId,
          'qty_pieces': qty,
          'unit_cost': buyPrice,
          'input_unit': 'carton',
        });

        await txn.insert('stock_balances', {
          'warehouse_id': mainWarehouseId,
          'product_id': prodId,
          'quantity_pieces': qty,
        });

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': mainWarehouseId,
          'product_id': prodId,
          'movement_type': 'purchase',
          'qty_pieces': qty,
          'ref_id': purchaseId,
          'created_by': adminId,
          'notes': 'توريد فاتورة PUR-2026-001',
          'created_at': isoAgo(const Duration(days: 14)),
        });
      }

      // 5. Active rep custody voucher (Rep 1: خالد العتيبي)
      final dispatchId = _uuid.v4();
      await txn.insert('dispatch_vouchers', {
        'id': dispatchId,
        'voucher_no': 'DSP-2026-001',
        'rep_user_id': rep1Id,
        'rep_warehouse_id': rep1WarehouseId,
        'voucher_type': 'dispatch',
        'status': 'confirmed',
        'created_by': adminId,
        'confirmed_at': isoAgo(const Duration(days: 3)),
        'notes': 'صرف خط سير شرق المدينة',
        'created_at': isoAgo(const Duration(days: 3, hours: 1)),
      });

      final custodyAllocations = <Map<String, Object>>[
        {'index': 0, 'qty': 24}, // 2 cartons زيت ذرة
        {'index': 1, 'qty': 40}, // 2 cartons أرز
        {'index': 4, 'qty': 24}, // 2 cartons صلصة
      ];

      for (final alloc in custodyAllocations) {
        final prod = seedProducts[alloc['index'] as int];
        final prodId = prod['id'] as String;
        final qty = alloc['qty'] as int;

        await txn.insert('dispatch_items', {
          'id': _uuid.v4(),
          'voucher_id': dispatchId,
          'product_id': prodId,
          'qty_pieces': qty,
        });

        // Deduct from main warehouse
        final currentMain = prod['initial_main_pieces'] as int;
        await txn.update(
          'stock_balances',
          {'quantity_pieces': currentMain - qty},
          where: 'warehouse_id = ? AND product_id = ?',
          whereArgs: [mainWarehouseId, prodId],
        );

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': mainWarehouseId,
          'product_id': prodId,
          'movement_type': 'dispatch_out',
          'qty_pieces': -qty,
          'ref_id': dispatchId,
          'created_by': adminId,
          'notes': 'صرف عهدة رقم DSP-2026-001 إلى خالد العتيبي',
          'created_at': isoAgo(const Duration(days: 3)),
        });

        // Add to rep 1 warehouse
        await txn.insert('stock_balances', {
          'warehouse_id': rep1WarehouseId,
          'product_id': prodId,
          'quantity_pieces': qty,
        });

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': rep1WarehouseId,
          'product_id': prodId,
          'movement_type': 'dispatch_in',
          'qty_pieces': qty,
          'ref_id': dispatchId,
          'created_by': rep1Id,
          'notes': 'استلام عهدة رقم DSP-2026-001',
          'created_at': isoAgo(const Duration(days: 3)),
        });
      }

      // 6. 4 Sample Customers + Sales Invoices + Ledger Entries
      final customersData = [
        {
          'id': _uuid.v4(),
          'name': 'سوبر ماركت البركة',
          'phone': '01033445566',
          'address': 'شارع التحرير - الدور الأرضي',
          'notes': 'عميل جملة أسبوعي',
        },
        {
          'id': _uuid.v4(),
          'name': 'أسواق الأمانة الحديثة',
          'phone': '01244556677',
          'address': 'ميدان المحطة - بجوار البريد',
          'notes': 'تحصيل كل ثلاثاء',
        },
        {
          'id': _uuid.v4(),
          'name': 'بقالة النور السريع',
          'phone': '01155667788',
          'address': 'حي الزهور - شارع 15',
          'notes': 'يفضل الدفع بالمحفظة أو النقدي',
        },
        {
          'id': _uuid.v4(),
          'name': 'هايبر الصفوة',
          'phone': '01566778899',
          'address': 'طريق الكورنيش - برج 4',
          'notes': 'توريد منتظم كل أسبوعين',
        },
      ];

      for (final c in customersData) {
        await txn.insert('customers', {
          ...c,
          'created_at': isoAgo(const Duration(days: 15)),
        });
      }

      // Sample invoice 1 for customer 0 (total 1824, paid 1000 -> due 824)
      final inv1Id = _uuid.v4();
      await txn.insert('sales_invoices', {
        'id': inv1Id,
        'invoice_no': 'SAL-2026-001',
        'customer_id': customersData[0]['id'],
        'warehouse_id': rep1WarehouseId,
        'created_by': rep1Id,
        'total_amount': 1824.0,
        'paid_amount': 1000.0,
        'notes': 'تسليم مباشر من عهدة المندوب',
        'created_at': isoAgo(const Duration(days: 2)),
      });
      await txn.insert('sales_items', {
        'id': _uuid.v4(),
        'invoice_id': inv1Id,
        'product_id': seedProducts[0]['id'],
        'qty_pieces': 12,
        'unit_price': 76.0,
      });
      await txn.insert('sales_items', {
        'id': _uuid.v4(),
        'invoice_id': inv1Id,
        'product_id': seedProducts[1]['id'],
        'qty_pieces': 25,
        'unit_price': 36.48,
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[0]['id'],
        'entry_type': 'invoice',
        'amount': 1824.0,
        'payment_method': null,
        'ref_id': inv1Id,
        'collected_by_user_id': rep1Id,
        'notes': 'فاتورة مبيعات SAL-2026-001',
        'created_at': isoAgo(const Duration(days: 2)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[0]['id'],
        'entry_type': 'payment',
        'amount': 1000.0,
        'payment_method': 'cash',
        'ref_id': inv1Id,
        'collected_by_user_id': rep1Id,
        'notes': 'دفعة نقدية عند التسليم',
        'created_at': isoAgo(const Duration(days: 2)),
      });

      // Sample invoice 2 for customer 1 (total 2450, paid 850 -> due 1600)
      final inv2Id = _uuid.v4();
      await txn.insert('sales_invoices', {
        'id': inv2Id,
        'invoice_no': 'SAL-2026-002',
        'customer_id': customersData[1]['id'],
        'warehouse_id': mainWarehouseId,
        'created_by': adminId,
        'total_amount': 2450.0,
        'paid_amount': 850.0,
        'notes': 'فاتورة جملة من المخزن الرئيسي',
        'created_at': isoAgo(const Duration(days: 1, hours: 6)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[1]['id'],
        'entry_type': 'invoice',
        'amount': 2450.0,
        'payment_method': null,
        'ref_id': inv2Id,
        'collected_by_user_id': adminId,
        'notes': 'فاتورة مبيعات SAL-2026-002',
        'created_at': isoAgo(const Duration(days: 1, hours: 6)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[1]['id'],
        'entry_type': 'payment',
        'amount': 850.0,
        'payment_method': 'transfer',
        'ref_id': inv2Id,
        'collected_by_user_id': adminId,
        'notes': 'تحويل بنكي مقدم',
        'created_at': isoAgo(const Duration(days: 1, hours: 5)),
      });

      // Sample ledger for customer 2 (total 950, paid 950 -> settled 0)
      final inv3Id = _uuid.v4();
      await txn.insert('sales_invoices', {
        'id': inv3Id,
        'invoice_no': 'SAL-2026-003',
        'customer_id': customersData[2]['id'],
        'warehouse_id': rep1WarehouseId,
        'created_by': rep1Id,
        'total_amount': 950.0,
        'paid_amount': 950.0,
        'notes': 'مسددة بالكامل',
        'created_at': isoAgo(const Duration(days: 1)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[2]['id'],
        'entry_type': 'invoice',
        'amount': 950.0,
        'payment_method': null,
        'ref_id': inv3Id,
        'collected_by_user_id': rep1Id,
        'notes': 'فاتورة مبيعات SAL-2026-003',
        'created_at': isoAgo(const Duration(days: 1)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[2]['id'],
        'entry_type': 'payment',
        'amount': 950.0,
        'payment_method': 'wallet',
        'ref_id': inv3Id,
        'collected_by_user_id': rep1Id,
        'notes': 'سداد كامل عبر المحفظة الإلكترونية',
        'created_at': isoAgo(const Duration(hours: 18)),
      });

      // Sample ledger for customer 3 (total 3200, paid 1200 -> due 2000)
      final inv4Id = _uuid.v4();
      await txn.insert('sales_invoices', {
        'id': inv4Id,
        'invoice_no': 'SAL-2026-004',
        'customer_id': customersData[3]['id'],
        'warehouse_id': mainWarehouseId,
        'created_by': adminId,
        'total_amount': 3200.0,
        'paid_amount': 1200.0,
        'notes': 'توريد آجل جزئي',
        'created_at': isoAgo(const Duration(hours: 10)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[3]['id'],
        'entry_type': 'invoice',
        'amount': 3200.0,
        'payment_method': null,
        'ref_id': inv4Id,
        'collected_by_user_id': adminId,
        'notes': 'فاتورة مبيعات SAL-2026-004',
        'created_at': isoAgo(const Duration(hours: 10)),
      });
      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customersData[3]['id'],
        'entry_type': 'payment',
        'amount': 1200.0,
        'payment_method': 'cash',
        'ref_id': inv4Id,
        'collected_by_user_id': adminId,
        'notes': 'دفعة أولى نقداً',
        'created_at': isoAgo(const Duration(hours: 9)),
      });
    });
  }

  Future<List<AppUser>> getUsers({bool activeOnly = true}) async {
    final db = await database;
    final rows = await db.query(
      'users',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: "CASE WHEN role = 'admin' THEN 0 ELSE 1 END, created_at ASC",
    );
    return rows.map(AppUser.fromMap).toList();
  }

  Future<Warehouse?> getMainWarehouse() async {
    final db = await database;
    final rows = await db.query(
      'warehouses',
      where: "type = 'main'",
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Warehouse.fromMap(rows.first);
  }

  Future<Warehouse?> getRepWarehouse(String userId) async {
    final db = await database;
    final rows = await db.query(
      'warehouses',
      where: "type = 'rep' AND owner_user_id = ?",
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Warehouse.fromMap(rows.first);
  }

  Future<List<WarehouseStockItem>> getRepCustodyStock(String userId) async {
    final warehouse = await getRepWarehouse(userId);
    if (warehouse == null) return const [];

    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT p.*, sb.quantity_pieces
      FROM stock_balances sb
      INNER JOIN products p ON p.id = sb.product_id
      WHERE sb.warehouse_id = ? AND sb.quantity_pieces > 0 AND p.is_active = 1
      ORDER BY p.name ASC
      ''',
      [warehouse.id],
    );

    return rows
        .map(
          (row) => WarehouseStockItem(
            product: Product.fromMap(row),
            quantityPieces: (row['quantity_pieces'] as num).toInt(),
          ),
        )
        .toList();
  }

  Future<DashboardSummary> getDashboardSummary() async {
    final db = await database;

    final productCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM products WHERE is_active = 1',
    );
    final totalProductsCount = (productCountRows.first['cnt'] as num).toInt();

    // Main warehouse totals & low stock alerts
    final mainWarehouse = await getMainWarehouse();
    final mainId = mainWarehouse?.id ?? '';

    final mainStockRows = await db.rawQuery(
      '''
      SELECT
        p.*,
        COALESCE(sb.quantity_pieces, 0) AS main_qty
      FROM products p
      LEFT JOIN stock_balances sb
        ON sb.product_id = p.id AND sb.warehouse_id = ?
      WHERE p.is_active = 1
      ORDER BY main_qty ASC, p.name ASC
      ''',
      [mainId],
    );

    final lowStockItems = <LowStockItem>[];
    int mainStockTotalPieces = 0;
    double mainStockTotalValue = 0;

    for (final row in mainStockRows) {
      final product = Product.fromMap(row);
      final qty = (row['main_qty'] as num).toInt();
      mainStockTotalPieces += qty;
      mainStockTotalValue += qty * product.buyPrice;

      if (qty <= product.minStockPieces) {
        lowStockItems.add(
          LowStockItem(product: product, mainQuantityPieces: qty),
        );
      }
    }

    // Rep custody balances grouped by rep user
    final repRows = await db.rawQuery('''
      SELECT
        u.*,
        w.id AS rep_warehouse_id,
        COALESCE(SUM(sb.quantity_pieces), 0) AS total_pieces,
        COALESCE(SUM(sb.quantity_pieces * p.sell_price), 0.0) AS total_value,
        COALESCE(SUM(CASE WHEN sb.quantity_pieces > 0 THEN 1 ELSE 0 END), 0) AS distinct_products,
        (
          SELECT COUNT(*)
          FROM dispatch_vouchers dv
          WHERE dv.rep_user_id = u.id AND dv.status = 'pending'
        ) AS pending_vouchers
      FROM users u
      INNER JOIN warehouses w
        ON w.owner_user_id = u.id AND w.type = 'rep'
      LEFT JOIN stock_balances sb
        ON sb.warehouse_id = w.id
      LEFT JOIN products p
        ON p.id = sb.product_id AND p.is_active = 1
      WHERE u.role = 'rep' AND u.is_active = 1
      GROUP BY u.id, w.id
      ORDER BY total_value DESC, u.name ASC
    ''');

    final repCustodies = <RepCustodySummary>[];
    int totalRepCustodyPieces = 0;
    double totalRepCustodyValue = 0;

    for (final row in repRows) {
      final pieces = (row['total_pieces'] as num).toInt();
      final value = (row['total_value'] as num).toDouble();
      totalRepCustodyPieces += pieces;
      totalRepCustodyValue += value;

      repCustodies.add(
        RepCustodySummary(
          repUser: AppUser.fromMap(row),
          warehouseId: row['rep_warehouse_id'] as String,
          totalPieces: pieces,
          totalValue: value,
          distinctProducts: (row['distinct_products'] as num).toInt(),
          pendingVouchersCount: (row['pending_vouchers'] as num).toInt(),
        ),
      );
    }

    // Customer receivables from customer_ledger
    final customerRows = await db.rawQuery('''
      SELECT
        c.id,
        c.name,
        COALESCE(c.phone, '') AS phone,
        COALESCE(c.address, '') AS address,
        COALESCE(SUM(CASE WHEN cl.entry_type = 'invoice' THEN cl.amount ELSE 0 END), 0.0) AS total_invoiced,
        COALESCE(SUM(CASE WHEN cl.entry_type = 'payment' THEN cl.amount ELSE 0 END), 0.0) AS total_paid,
        COALESCE(SUM(CASE WHEN cl.entry_type = 'return' THEN cl.amount ELSE 0 END), 0.0) AS total_returned
      FROM customers c
      LEFT JOIN customer_ledger cl ON cl.customer_id = c.id
      GROUP BY c.id
      ORDER BY (total_invoiced - total_paid - total_returned) DESC, c.name ASC
    ''');

    final customerBalances = customerRows.map((row) {
      return CustomerBalanceSummary(
        id: row['id'] as String,
        name: row['name'] as String,
        phone: row['phone'] as String,
        address: row['address'] as String,
        totalInvoiced: (row['total_invoiced'] as num).toDouble(),
        totalPaid: (row['total_paid'] as num).toDouble(),
        totalReturned: (row['total_returned'] as num).toDouble(),
      );
    }).toList();

    final totalCustomerReceivables = customerBalances.fold<double>(
      0.0,
      (sum, item) => sum + item.balanceDue,
    );

    // Recent stock movements
    final movementRows = await db.rawQuery('''
      SELECT
        sm.id,
        p.name AS product_name,
        p.pieces_per_carton,
        w.name AS warehouse_name,
        sm.movement_type,
        sm.qty_pieces,
        COALESCE(sm.notes, '') AS notes,
        sm.created_at
      FROM stock_movements sm
      INNER JOIN products p ON p.id = sm.product_id
      INNER JOIN warehouses w ON w.id = sm.warehouse_id
      ORDER BY sm.created_at DESC
      LIMIT 8
    ''');

    final recentMovements = movementRows.map((row) {
      return RecentMovementItem(
        id: row['id'] as String,
        productName: row['product_name'] as String,
        warehouseName: row['warehouse_name'] as String,
        movementType: row['movement_type'] as String,
        qtyPieces: (row['qty_pieces'] as num).toInt(),
        piecesPerCarton: (row['pieces_per_carton'] as num).toInt(),
        notes: row['notes'] as String,
        createdAt: DateTime.parse(row['created_at'] as String),
      );
    }).toList();

    final paymentRows = await db.rawQuery('''
      SELECT
        cl.id,
        c.name AS customer_name,
        COALESCE(u.name, 'النظام') AS collector_name,
        cl.amount,
        cl.payment_method,
        COALESCE(cl.notes, '') AS notes,
        cl.created_at
      FROM customer_ledger cl
      INNER JOIN customers c ON c.id = cl.customer_id
      LEFT JOIN users u ON u.id = cl.collected_by_user_id
      WHERE cl.entry_type = 'payment'
      ORDER BY cl.created_at DESC
      LIMIT 6
    ''');

    final recentPayments = paymentRows.map((row) {
      return RecentPaymentItem(
        id: row['id'] as String,
        customerName: row['customer_name'] as String,
        collectorName: row['collector_name'] as String,
        amount: (row['amount'] as num).toDouble(),
        paymentMethod: row['payment_method'] as String?,
        notes: row['notes'] as String,
        createdAt: DateTime.parse(row['created_at'] as String),
      );
    }).toList();

    return DashboardSummary(
      totalProductsCount: totalProductsCount,
      lowStockCount: lowStockItems.length,
      totalRepCustodyPieces: totalRepCustodyPieces,
      totalRepCustodyValue: totalRepCustodyValue,
      totalCustomerReceivables: totalCustomerReceivables,
      mainStockTotalPieces: mainStockTotalPieces,
      mainStockTotalValue: mainStockTotalValue,
      lowStockItems: lowStockItems,
      repCustodies: repCustodies,
      customerBalances: customerBalances,
      recentMovements: recentMovements,
      recentPayments: recentPayments,
    );
  }

  Future<List<ProductWithStock>> getProductsWithStock() async {
    final db = await database;
    final mainWarehouse = await getMainWarehouse();
    final mainId = mainWarehouse?.id ?? '';

    final rows = await db.rawQuery(
      '''
      SELECT
        p.*,
        COALESCE(main_sb.quantity_pieces, 0) AS main_qty,
        COALESCE(
          (
            SELECT SUM(rep_sb.quantity_pieces)
            FROM stock_balances rep_sb
            INNER JOIN warehouses rw ON rw.id = rep_sb.warehouse_id
            WHERE rw.type = 'rep' AND rep_sb.product_id = p.id
          ),
          0
        ) AS rep_qty
      FROM products p
      LEFT JOIN stock_balances main_sb
        ON main_sb.product_id = p.id AND main_sb.warehouse_id = ?
      WHERE p.is_active = 1
      ORDER BY p.name ASC
      ''',
      [mainId],
    );

    return rows.map((row) {
      return ProductWithStock(
        product: Product.fromMap(row),
        mainStockPieces: (row['main_qty'] as num).toInt(),
        totalRepCustodyPieces: (row['rep_qty'] as num).toInt(),
      );
    }).toList();
  }

  Future<ProductWithStock?> getProductDetailsById(String productId) async {
    final db = await database;
    final mainWarehouse = await getMainWarehouse();
    final mainId = mainWarehouse?.id ?? '';

    final prodRows = await db.rawQuery(
      '''
      SELECT
        p.*,
        COALESCE(main_sb.quantity_pieces, 0) AS main_qty
      FROM products p
      LEFT JOIN stock_balances main_sb
        ON main_sb.product_id = p.id AND main_sb.warehouse_id = ?
      WHERE p.id = ? AND p.is_active = 1
      LIMIT 1
      ''',
      [mainId, productId],
    );

    if (prodRows.isEmpty) return null;
    final product = Product.fromMap(prodRows.first);
    final mainQty = (prodRows.first['main_qty'] as num).toInt();

    final repRows = await db.rawQuery(
      '''
      SELECT
        u.*,
        w.id AS rep_warehouse_id,
        COALESCE(sb.quantity_pieces, 0) AS rep_qty
      FROM users u
      INNER JOIN warehouses w
        ON w.owner_user_id = u.id AND w.type = 'rep'
      LEFT JOIN stock_balances sb
        ON sb.warehouse_id = w.id AND sb.product_id = ?
      WHERE u.role = 'rep' AND u.is_active = 1
      ORDER BY rep_qty DESC, u.name ASC
      ''',
      [productId],
    );

    int totalRep = 0;
    final repBalances = <RepProductBalance>[];
    for (final row in repRows) {
      final qty = (row['rep_qty'] as num).toInt();
      totalRep += qty;
      repBalances.add(
        RepProductBalance(
          repUser: AppUser.fromMap(row),
          warehouseId: row['rep_warehouse_id'] as String,
          quantityPieces: qty,
        ),
      );
    }

    return ProductWithStock(
      product: product,
      mainStockPieces: mainQty,
      totalRepCustodyPieces: totalRep,
      repBalances: repBalances,
    );
  }

  Future<BarcodeLookupResult?> findProductByBarcodeOrCode(String rawInput) async {
    final query = rawInput.trim();
    if (query.isEmpty) return null;

    final db = await database;
    final rows = await db.query(
      'products',
      where:
          'is_active = 1 AND (unit_barcode = ? OR carton_barcode = ? OR LOWER(code) = LOWER(?))',
      whereArgs: [query, query, query],
      limit: 1,
    );

    if (rows.isEmpty) return null;
    final product = Product.fromMap(rows.first);
    final details = await getProductDetailsById(product.id);
    if (details == null) return null;

    final isCarton =
        product.cartonBarcode != null && product.cartonBarcode == query;
    return BarcodeLookupResult(
      details: details,
      isCartonBarcode: isCarton,
    );
  }

  Future<String> getNextProductCode() async {
    final db = await database;
    final rows = await db.query('products', columns: ['code']);
    int maxNum = 100;
    final regex = RegExp(r'^PRD-(\d+)$', caseSensitive: false);
    for (final row in rows) {
      final code = (row['code'] as String?) ?? '';
      final match = regex.firstMatch(code.trim());
      if (match != null) {
        final numVal = int.tryParse(match.group(1) ?? '');
        if (numVal != null && numVal > maxNum) {
          maxNum = numVal;
        }
      }
    }
    return 'PRD-${maxNum + 1}';
  }

  Future<bool> isProductCodeUnique(
    String code, {
    String? excludeProductId,
  }) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return false;
    final db = await database;
    final rows = await db.query(
      'products',
      columns: ['id'],
      where: excludeProductId == null
          ? 'LOWER(code) = LOWER(?)'
          : 'LOWER(code) = LOWER(?) AND id != ?',
      whereArgs:
          excludeProductId == null ? [trimmed] : [trimmed, excludeProductId],
      limit: 1,
    );
    return rows.isEmpty;
  }

  Future<bool> isBarcodeUnique(
    String barcode, {
    String? excludeProductId,
  }) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return true;
    final db = await database;
    final rows = await db.query(
      'products',
      columns: ['id'],
      where: excludeProductId == null
          ? '(unit_barcode = ? OR carton_barcode = ?)'
          : '(unit_barcode = ? OR carton_barcode = ?) AND id != ?',
      whereArgs: excludeProductId == null
          ? [trimmed, trimmed]
          : [trimmed, trimmed, excludeProductId],
      limit: 1,
    );
    return rows.isEmpty;
  }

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
  }) async {
    final db = await database;
    final cleanCode = code.trim();
    final cleanName = name.trim();
    final cleanCategory = category.trim().isEmpty ? 'عام' : category.trim();
    final cleanUnit =
        (unitBarcode?.trim().isEmpty ?? true) ? null : unitBarcode!.trim();
    final cleanCarton =
        (cartonBarcode?.trim().isEmpty ?? true) ? null : cartonBarcode!.trim();

    if (cleanUnit != null &&
        cleanCarton != null &&
        cleanUnit == cleanCarton) {
      throw ArgumentError('لا يمكن تطابق باركود القطعة مع باركود الكرتونة.');
    }

    if (!await isProductCodeUnique(cleanCode, excludeProductId: id)) {
      throw ArgumentError('كود الصنف "$cleanCode" مستخدم لصنف آخر.');
    }
    if (cleanUnit != null &&
        !await isBarcodeUnique(cleanUnit, excludeProductId: id)) {
      throw ArgumentError('باركود القطعة "$cleanUnit" مستخدم لصنف آخر.');
    }
    if (cleanCarton != null &&
        !await isBarcodeUnique(cleanCarton, excludeProductId: id)) {
      throw ArgumentError('باركود الكرتونة "$cleanCarton" مستخدم لصنف آخر.');
    }

    final nowIso = DateTime.now().toIso8601String();
    final productId = id ?? _uuid.v4();

    return db.transaction((txn) async {
      if (id == null) {
        final data = <String, Object?>{
          'id': productId,
          'code': cleanCode,
          'name': cleanName,
          'category': cleanCategory,
          'unit_barcode': cleanUnit,
          'carton_barcode': cleanCarton,
          'pieces_per_carton': piecesPerCarton < 1 ? 1 : piecesPerCarton,
          'buy_price': buyPrice,
          'sell_price': sellPrice,
          'min_stock_pieces': minStockPieces,
          'is_active': 1,
          'created_at': nowIso,
        };
        await txn.insert('products', data);
        return Product.fromMap(data);
      } else {
        await txn.update(
          'products',
          {
            'code': cleanCode,
            'name': cleanName,
            'category': cleanCategory,
            'unit_barcode': cleanUnit,
            'carton_barcode': cleanCarton,
            'pieces_per_carton': piecesPerCarton < 1 ? 1 : piecesPerCarton,
            'buy_price': buyPrice,
            'sell_price': sellPrice,
            'min_stock_pieces': minStockPieces,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        final rows = await txn.query(
          'products',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        return Product.fromMap(rows.first);
      }
    });
  }

  Future<String> getNextPurchaseInvoiceNo() async {
    final db = await database;
    final rows = await db.query('purchase_invoices', columns: ['invoice_no']);
    final year = DateTime.now().year;
    final prefix = 'PUR-$year-';
    int maxSeq = 0;
    for (final row in rows) {
      final invNo = (row['invoice_no'] as String?) ?? '';
      if (invNo.startsWith(prefix)) {
        final seq = int.tryParse(invNo.substring(prefix.length));
        if (seq != null && seq > maxSeq) {
          maxSeq = seq;
        }
      }
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(3, '0')}';
  }

  Future<List<PurchaseInvoiceSummary>> getPurchaseInvoices() async {
    final db = await database;
    final invoiceRows = await db.rawQuery('''
      SELECT
        pi.*,
        COALESCE(u.name, 'النظام') AS created_by_name
      FROM purchase_invoices pi
      LEFT JOIN users u ON u.id = pi.created_by
      ORDER BY pi.created_at DESC
    ''');

    final itemRows = await db.rawQuery('''
      SELECT
        pit.*,
        p.name AS product_name,
        p.code AS product_code,
        p.pieces_per_carton
      FROM purchase_items pit
      INNER JOIN products p ON p.id = pit.product_id
      ORDER BY pit.rowid ASC
    ''');

    final itemsByInvoice = <String, List<PurchaseInvoiceItemDetail>>{};
    for (final row in itemRows) {
      final detail = PurchaseInvoiceItemDetail(
        id: row['id'] as String,
        invoiceId: row['invoice_id'] as String,
        productId: row['product_id'] as String,
        productName: row['product_name'] as String,
        productCode: row['product_code'] as String,
        piecesPerCarton: (row['pieces_per_carton'] as num).toInt(),
        qtyPieces: (row['qty_pieces'] as num).toInt(),
        unitCost: (row['unit_cost'] as num).toDouble(),
        inputUnit: row['input_unit'] as String,
      );
      itemsByInvoice.putIfAbsent(detail.invoiceId, () => []).add(detail);
    }

    return invoiceRows.map((row) {
      final id = row['id'] as String;
      return PurchaseInvoiceSummary(
        id: id,
        invoiceNo: row['invoice_no'] as String,
        supplierName: row['supplier_name'] as String,
        totalAmount: (row['total_amount'] as num).toDouble(),
        createdByName: row['created_by_name'] as String,
        notes: (row['notes'] as String?) ?? '',
        createdAt: DateTime.parse(row['created_at'] as String),
        items: itemsByInvoice[id] ?? const [],
      );
    }).toList();
  }

  Future<String> createPurchaseInvoice({
    required String invoiceNo,
    required String supplierName,
    required String createdBy,
    String? notes,
    required List<NewPurchaseLineInput> items,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('يجب إضافة صنف واحد على الأقل في فاتورة المشتريات.');
    }

    final db = await database;
    final mainWarehouse = await getMainWarehouse();
    if (mainWarehouse == null) {
      throw StateError('المخزن الرئيسي غير موجود.');
    }

    final invoiceId = _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();
    final cleanSupplier = supplierName.trim().isEmpty
        ? 'مورد نقدي'
        : supplierName.trim();
    final totalAmount = items.fold<double>(
      0.0,
      (sum, item) => sum + (item.qtyPieces * item.unitCost),
    );

    await db.transaction((txn) async {
      await txn.insert('purchase_invoices', {
        'id': invoiceId,
        'invoice_no': invoiceNo.trim(),
        'supplier_name': cleanSupplier,
        'total_amount': totalAmount,
        'created_by': createdBy,
        'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        'created_at': nowIso,
      });

      for (final line in items) {
        await txn.insert('purchase_items', {
          'id': _uuid.v4(),
          'invoice_id': invoiceId,
          'product_id': line.productId,
          'qty_pieces': line.qtyPieces,
          'unit_cost': line.unitCost,
          'input_unit': line.inputUnit,
        });

        await txn.rawInsert(
          '''
          INSERT INTO stock_balances (warehouse_id, product_id, quantity_pieces)
          VALUES (?, ?, ?)
          ON CONFLICT (warehouse_id, product_id)
          DO UPDATE SET quantity_pieces = quantity_pieces + excluded.quantity_pieces
          ''',
          [mainWarehouse.id, line.productId, line.qtyPieces],
        );

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': mainWarehouse.id,
          'product_id': line.productId,
          'movement_type': 'purchase',
          'qty_pieces': line.qtyPieces,
          'ref_id': invoiceId,
          'created_by': createdBy,
          'notes': 'توريد فاتورة ${invoiceNo.trim()} — $cleanSupplier',
          'created_at': nowIso,
        });
      }
    });

    return invoiceId;
  }

  /// Applies an atomic stock adjustment on the main warehouse and returns the
  /// signed variance (`actualMainPieces - systemPieces`).
  Future<int> applyStockAdjustment({
    required String productId,
    required int actualMainPieces,
    required String createdBy,
    String? notes,
  }) async {
    final db = await database;
    final mainWarehouse = await getMainWarehouse();
    if (mainWarehouse == null) {
      throw StateError('المخزن الرئيسي غير موجود.');
    }

    final nowIso = DateTime.now().toIso8601String();
    return db.transaction((txn) async {
      final rows = await txn.query(
        'stock_balances',
        columns: ['quantity_pieces'],
        where: 'warehouse_id = ? AND product_id = ?',
        whereArgs: [mainWarehouse.id, productId],
        limit: 1,
      );
      final currentPieces =
          rows.isEmpty ? 0 : (rows.first['quantity_pieces'] as num).toInt();
      final delta = actualMainPieces - currentPieces;
      if (delta == 0) return 0;

      await txn.rawInsert(
        '''
        INSERT INTO stock_balances (warehouse_id, product_id, quantity_pieces)
        VALUES (?, ?, ?)
        ON CONFLICT (warehouse_id, product_id)
        DO UPDATE SET quantity_pieces = excluded.quantity_pieces
        ''',
        [mainWarehouse.id, productId, actualMainPieces],
      );

      await txn.insert('stock_movements', {
        'id': _uuid.v4(),
        'warehouse_id': mainWarehouse.id,
        'product_id': productId,
        'movement_type': 'adjustment',
        'qty_pieces': delta,
        'ref_id': null,
        'created_by': createdBy,
        'notes': notes?.trim().isEmpty ?? true
            ? 'تسوية جرد سريع للمخزن الرئيسي'
            : notes!.trim(),
        'created_at': nowIso,
      });

      return delta;
    });
  }

  Future<String> _nextSequenceNumber({
    required String table,
    required String column,
    required String prefixBase,
  }) async {
    final db = await database;
    final rows = await db.query(table, columns: [column]);
    final year = DateTime.now().year;
    final prefix = '$prefixBase-$year-';
    int maxSeq = 0;
    for (final row in rows) {
      final val = (row[column] as String?) ?? '';
      if (val.startsWith(prefix)) {
        final seq = int.tryParse(val.substring(prefix.length));
        if (seq != null && seq > maxSeq) {
          maxSeq = seq;
        }
      }
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(3, '0')}';
  }

  Future<String> getNextDispatchVoucherNo({required String voucherType}) {
    return _nextSequenceNumber(
      table: 'dispatch_vouchers',
      column: 'voucher_no',
      prefixBase: voucherType == 'return' ? 'RET' : 'DSP',
    );
  }

  Future<String> getNextSalesInvoiceNo() {
    return _nextSequenceNumber(
      table: 'sales_invoices',
      column: 'invoice_no',
      prefixBase: 'SAL',
    );
  }

  Future<Map<String, int>> getWarehouseStockMap(String warehouseId) async {
    final db = await database;
    final rows = await db.query(
      'stock_balances',
      columns: ['product_id', 'quantity_pieces'],
      where: 'warehouse_id = ?',
      whereArgs: [warehouseId],
    );
    return {
      for (final r in rows)
        r['product_id'] as String: (r['quantity_pieces'] as num).toInt(),
    };
  }

  Future<List<DispatchVoucherSummary>> getDispatchVouchers({
    String? repUserId,
    String? status,
  }) async {
    final db = await database;
    final whereParts = <String>[];
    final whereArgs = <Object?>[];

    if (repUserId != null) {
      whereParts.add('dv.rep_user_id = ?');
      whereArgs.add(repUserId);
    }
    if (status != null) {
      whereParts.add('dv.status = ?');
      whereArgs.add(status);
    }

    final whereClause =
        whereParts.isEmpty ? '' : 'WHERE ${whereParts.join(' AND ')}';

    final voucherRows = await db.rawQuery('''
      SELECT
        dv.*,
        rep.name AS rep_name,
        COALESCE(creator.name, 'النظام') AS created_by_name
      FROM dispatch_vouchers dv
      INNER JOIN users rep ON rep.id = dv.rep_user_id
      LEFT JOIN users creator ON creator.id = dv.created_by
      $whereClause
      ORDER BY dv.created_at DESC
    ''', whereArgs);

    if (voucherRows.isEmpty) return const [];

    final voucherIds = voucherRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(voucherIds.length, '?').join(',');
    final itemRows = await db.rawQuery('''
      SELECT
        di.*,
        p.name AS product_name,
        p.code AS product_code,
        p.pieces_per_carton
      FROM dispatch_items di
      INNER JOIN products p ON p.id = di.product_id
      WHERE di.voucher_id IN ($placeholders)
      ORDER BY di.rowid ASC
    ''', voucherIds);

    final itemsByVoucher = <String, List<DispatchVoucherItemDetail>>{};
    for (final row in itemRows) {
      final detail = DispatchVoucherItemDetail(
        id: row['id'] as String,
        voucherId: row['voucher_id'] as String,
        productId: row['product_id'] as String,
        productName: row['product_name'] as String,
        productCode: row['product_code'] as String,
        piecesPerCarton: (row['pieces_per_carton'] as num).toInt(),
        qtyPieces: (row['qty_pieces'] as num).toInt(),
      );
      itemsByVoucher.putIfAbsent(detail.voucherId, () => []).add(detail);
    }

    return voucherRows.map((row) {
      final id = row['id'] as String;
      final confirmedRaw = row['confirmed_at'] as String?;
      return DispatchVoucherSummary(
        id: id,
        voucherNo: row['voucher_no'] as String,
        repUserId: row['rep_user_id'] as String,
        repName: row['rep_name'] as String,
        repWarehouseId: row['rep_warehouse_id'] as String,
        voucherType: row['voucher_type'] as String,
        status: row['status'] as String,
        createdByName: row['created_by_name'] as String,
        confirmedAt:
            confirmedRaw == null ? null : DateTime.parse(confirmedRaw),
        notes: (row['notes'] as String?) ?? '',
        createdAt: DateTime.parse(row['created_at'] as String),
        items: itemsByVoucher[id] ?? const [],
      );
    }).toList();
  }

  Future<List<RepCustodyBreakdownItem>> getRepCustodyBreakdown(
    String repUserId,
  ) async {
    final repWarehouse = await getRepWarehouse(repUserId);
    if (repWarehouse == null) return const [];

    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT
        p.*,
        COALESCE(
          (
            SELECT SUM(di.qty_pieces)
            FROM dispatch_items di
            INNER JOIN dispatch_vouchers dv ON dv.id = di.voucher_id
            WHERE dv.rep_user_id = ?
              AND dv.voucher_type = 'dispatch'
              AND dv.status = 'confirmed'
              AND di.product_id = p.id
          ),
          0
        ) AS dispatched_qty,
        COALESCE(
          (
            SELECT SUM(si.qty_pieces)
            FROM sales_items si
            INNER JOIN sales_invoices s ON s.id = si.invoice_id
            WHERE s.warehouse_id = ?
              AND si.product_id = p.id
          ),
          0
        ) AS sold_qty,
        COALESCE(
          (
            SELECT SUM(di.qty_pieces)
            FROM dispatch_items di
            INNER JOIN dispatch_vouchers dv ON dv.id = di.voucher_id
            WHERE dv.rep_user_id = ?
              AND dv.voucher_type = 'return'
              AND dv.status = 'confirmed'
              AND di.product_id = p.id
          ),
          0
        ) AS returned_qty,
        COALESCE(sb.quantity_pieces, 0) AS remaining_qty
      FROM products p
      LEFT JOIN stock_balances sb
        ON sb.warehouse_id = ? AND sb.product_id = p.id
      WHERE p.is_active = 1
      ORDER BY remaining_qty DESC, dispatched_qty DESC, p.name ASC
      ''',
      [repUserId, repWarehouse.id, repUserId, repWarehouse.id],
    );

    final result = <RepCustodyBreakdownItem>[];
    for (final row in rows) {
      final dispatched = (row['dispatched_qty'] as num).toInt();
      final sold = (row['sold_qty'] as num).toInt();
      final returned = (row['returned_qty'] as num).toInt();
      final remaining = (row['remaining_qty'] as num).toInt();
      if (dispatched > 0 || sold > 0 || returned > 0 || remaining > 0) {
        result.add(
          RepCustodyBreakdownItem(
            product: Product.fromMap(row),
            dispatchedPieces: dispatched,
            soldPieces: sold,
            returnedPieces: returned,
            remainingPieces: remaining,
          ),
        );
      }
    }
    return result;
  }

  Future<Map<String, int>> _mergeAndValidateWarehouseStock(
    Transaction txn, {
    required String warehouseId,
    required List<({String productId, int qtyPieces})> lines,
    required String warehouseLabel,
  }) async {
    final grouped = <String, int>{};
    for (final line in lines) {
      if (line.qtyPieces <= 0) continue;
      grouped[line.productId] = (grouped[line.productId] ?? 0) + line.qtyPieces;
    }
    if (grouped.isEmpty) {
      throw ArgumentError('يجب إضافة صنف واحد بكمية أكبر من صفر.');
    }

    for (final entry in grouped.entries) {
      final balRows = await txn.query(
        'stock_balances',
        columns: ['quantity_pieces'],
        where: 'warehouse_id = ? AND product_id = ?',
        whereArgs: [warehouseId, entry.key],
        limit: 1,
      );
      final available =
          balRows.isEmpty ? 0 : (balRows.first['quantity_pieces'] as num).toInt();
      if (entry.value > available) {
        final prodRows = await txn.query(
          'products',
          columns: ['name'],
          where: 'id = ?',
          whereArgs: [entry.key],
          limit: 1,
        );
        final prodName = prodRows.isEmpty
            ? entry.key
            : (prodRows.first['name'] as String);
        throw ArgumentError(
          'الكمية المطلوبة من "$prodName" (${entry.value} قطعة) تتجاوز الرصيد المتاح في $warehouseLabel ($available قطعة).',
        );
      }
    }
    return grouped;
  }

  Future<String> createDispatchVoucher({
    required String voucherNo,
    required String repUserId,
    required String createdBy,
    String? notes,
    required List<NewDispatchLineInput> items,
  }) async {
    final db = await database;
    final mainWarehouse = await getMainWarehouse();
    final repWarehouse = await getRepWarehouse(repUserId);
    if (mainWarehouse == null || repWarehouse == null) {
      throw StateError('تعذر العثور على المخزن الرئيسي أو مخزن المندوب.');
    }

    final voucherId = _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final grouped = await _mergeAndValidateWarehouseStock(
        txn,
        warehouseId: mainWarehouse.id,
        lines: items
            .map((e) => (productId: e.productId, qtyPieces: e.qtyPieces))
            .toList(),
        warehouseLabel: 'المخزن الرئيسي',
      );

      final repRows = await txn.query(
        'users',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [repUserId],
        limit: 1,
      );
      final repName =
          repRows.isEmpty ? 'المندوب' : (repRows.first['name'] as String);

      await txn.insert('dispatch_vouchers', {
        'id': voucherId,
        'voucher_no': voucherNo.trim(),
        'rep_user_id': repUserId,
        'rep_warehouse_id': repWarehouse.id,
        'voucher_type': 'dispatch',
        'status': 'pending',
        'created_by': createdBy,
        'confirmed_at': null,
        'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        'created_at': nowIso,
      });

      for (final entry in grouped.entries) {
        await txn.insert('dispatch_items', {
          'id': _uuid.v4(),
          'voucher_id': voucherId,
          'product_id': entry.key,
          'qty_pieces': entry.value,
        });

        await txn.rawUpdate(
          '''
          UPDATE stock_balances
          SET quantity_pieces = quantity_pieces - ?
          WHERE warehouse_id = ? AND product_id = ?
          ''',
          [entry.value, mainWarehouse.id, entry.key],
        );

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': mainWarehouse.id,
          'product_id': entry.key,
          'movement_type': 'dispatch_out',
          'qty_pieces': -entry.value,
          'ref_id': voucherId,
          'created_by': createdBy,
          'notes': 'صرف عهدة رقم ${voucherNo.trim()} إلى $repName',
          'created_at': nowIso,
        });
      }
    });

    return voucherId;
  }

  Future<void> confirmDispatchVoucher({
    required String voucherId,
    required String repUserId,
  }) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final voucherRows = await txn.query(
        'dispatch_vouchers',
        where: 'id = ? AND rep_user_id = ?',
        whereArgs: [voucherId, repUserId],
        limit: 1,
      );
      if (voucherRows.isEmpty) {
        throw StateError('إذن الصرف غير موجود.');
      }
      final voucher = voucherRows.first;
      if (voucher['status'] == 'confirmed') {
        return;
      }

      final repWarehouseId = voucher['rep_warehouse_id'] as String;
      final voucherNo = voucher['voucher_no'] as String;

      final itemRows = await txn.query(
        'dispatch_items',
        where: 'voucher_id = ?',
        whereArgs: [voucherId],
      );

      await txn.update(
        'dispatch_vouchers',
        {'status': 'confirmed', 'confirmed_at': nowIso},
        where: 'id = ?',
        whereArgs: [voucherId],
      );

      for (final item in itemRows) {
        final productId = item['product_id'] as String;
        final qtyPieces = (item['qty_pieces'] as num).toInt();

        await txn.rawInsert(
          '''
          INSERT INTO stock_balances (warehouse_id, product_id, quantity_pieces)
          VALUES (?, ?, ?)
          ON CONFLICT (warehouse_id, product_id)
          DO UPDATE SET quantity_pieces = quantity_pieces + excluded.quantity_pieces
          ''',
          [repWarehouseId, productId, qtyPieces],
        );

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': repWarehouseId,
          'product_id': productId,
          'movement_type': 'dispatch_in',
          'qty_pieces': qtyPieces,
          'ref_id': voucherId,
          'created_by': repUserId,
          'notes': 'استلام عهدة رقم $voucherNo',
          'created_at': nowIso,
        });
      }
    });
  }

  Future<String> createRepReturnVoucher({
    required String voucherNo,
    required String repUserId,
    required String createdBy,
    String? notes,
    required List<NewDispatchLineInput> items,
  }) async {
    final db = await database;
    final mainWarehouse = await getMainWarehouse();
    final repWarehouse = await getRepWarehouse(repUserId);
    if (mainWarehouse == null || repWarehouse == null) {
      throw StateError('تعذر العثور على المخزن الرئيسي أو مخزن المندوب.');
    }

    final voucherId = _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final grouped = await _mergeAndValidateWarehouseStock(
        txn,
        warehouseId: repWarehouse.id,
        lines: items
            .map((e) => (productId: e.productId, qtyPieces: e.qtyPieces))
            .toList(),
        warehouseLabel: 'عهدة المندوب',
      );

      await txn.insert('dispatch_vouchers', {
        'id': voucherId,
        'voucher_no': voucherNo.trim(),
        'rep_user_id': repUserId,
        'rep_warehouse_id': repWarehouse.id,
        'voucher_type': 'return',
        'status': 'confirmed',
        'created_by': createdBy,
        'confirmed_at': nowIso,
        'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        'created_at': nowIso,
      });

      for (final entry in grouped.entries) {
        await txn.insert('dispatch_items', {
          'id': _uuid.v4(),
          'voucher_id': voucherId,
          'product_id': entry.key,
          'qty_pieces': entry.value,
        });

        await txn.rawUpdate(
          '''
          UPDATE stock_balances
          SET quantity_pieces = quantity_pieces - ?
          WHERE warehouse_id = ? AND product_id = ?
          ''',
          [entry.value, repWarehouse.id, entry.key],
        );

        await txn.rawInsert(
          '''
          INSERT INTO stock_balances (warehouse_id, product_id, quantity_pieces)
          VALUES (?, ?, ?)
          ON CONFLICT (warehouse_id, product_id)
          DO UPDATE SET quantity_pieces = quantity_pieces + excluded.quantity_pieces
          ''',
          [mainWarehouse.id, entry.key, entry.value],
        );

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': repWarehouse.id,
          'product_id': entry.key,
          'movement_type': 'rep_return_out',
          'qty_pieces': -entry.value,
          'ref_id': voucherId,
          'created_by': createdBy,
          'notes': 'مرتجع عهدة رقم ${voucherNo.trim()}',
          'created_at': nowIso,
        });

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': mainWarehouse.id,
          'product_id': entry.key,
          'movement_type': 'rep_return_in',
          'qty_pieces': entry.value,
          'ref_id': voucherId,
          'created_by': createdBy,
          'notes': 'استلام مرتجع عهدة رقم ${voucherNo.trim()}',
          'created_at': nowIso,
        });
      }
    });

    return voucherId;
  }

  Future<List<SalesInvoiceSummary>> getSalesInvoices({
    String? createdByUserId,
    int limit = 50,
  }) async {
    final db = await database;
    final whereClause =
        createdByUserId == null ? '' : 'WHERE si.created_by = ?';
    final args = <Object?>[
      ?createdByUserId,
      limit,
    ];

    final invoiceRows = await db.rawQuery('''
      SELECT
        si.*,
        c.name AS customer_name,
        w.name AS warehouse_name,
        COALESCE(u.name, 'النظام') AS created_by_name
      FROM sales_invoices si
      INNER JOIN customers c ON c.id = si.customer_id
      INNER JOIN warehouses w ON w.id = si.warehouse_id
      LEFT JOIN users u ON u.id = si.created_by
      $whereClause
      ORDER BY si.created_at DESC
      LIMIT ?
    ''', args);

    if (invoiceRows.isEmpty) return const [];

    final invoiceIds = invoiceRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(invoiceIds.length, '?').join(',');
    final itemRows = await db.rawQuery('''
      SELECT
        sit.*,
        p.name AS product_name,
        p.pieces_per_carton
      FROM sales_items sit
      INNER JOIN products p ON p.id = sit.product_id
      WHERE sit.invoice_id IN ($placeholders)
      ORDER BY sit.rowid ASC
    ''', invoiceIds);

    final itemsByInvoice = <String, List<SalesInvoiceItemDetail>>{};
    for (final row in itemRows) {
      final detail = SalesInvoiceItemDetail(
        id: row['id'] as String,
        invoiceId: row['invoice_id'] as String,
        productId: row['product_id'] as String,
        productName: row['product_name'] as String,
        piecesPerCarton: (row['pieces_per_carton'] as num).toInt(),
        qtyPieces: (row['qty_pieces'] as num).toInt(),
        unitPrice: (row['unit_price'] as num).toDouble(),
      );
      itemsByInvoice.putIfAbsent(detail.invoiceId, () => []).add(detail);
    }

    return invoiceRows.map((row) {
      final id = row['id'] as String;
      return SalesInvoiceSummary(
        id: id,
        invoiceNo: row['invoice_no'] as String,
        customerId: row['customer_id'] as String,
        customerName: row['customer_name'] as String,
        warehouseId: row['warehouse_id'] as String,
        warehouseName: row['warehouse_name'] as String,
        createdByName: row['created_by_name'] as String,
        totalAmount: (row['total_amount'] as num).toDouble(),
        paidAmount: (row['paid_amount'] as num).toDouble(),
        notes: (row['notes'] as String?) ?? '',
        createdAt: DateTime.parse(row['created_at'] as String),
        items: itemsByInvoice[id] ?? const [],
      );
    }).toList();
  }

  Future<String> createSalesInvoice({
    required String invoiceNo,
    required String customerId,
    required String warehouseId,
    required String createdBy,
    required double paidAmount,
    String paymentMethod = 'cash',
    String? notes,
    required List<NewSaleLineInput> items,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('يجب إضافة صنف واحد على الأقل في فاتورة البيع.');
    }
    if (paidAmount < 0) {
      throw ArgumentError('المبلغ المدفوع لا يمكن أن يكون سالباً.');
    }

    final db = await database;
    final invoiceId = _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();
    final totalAmount = items.fold<double>(
      0.0,
      (sum, item) => sum + (item.qtyPieces * item.unitPrice),
    );

    await db.transaction((txn) async {
      final warehouseRows = await txn.query(
        'warehouses',
        columns: ['name', 'type'],
        where: 'id = ?',
        whereArgs: [warehouseId],
        limit: 1,
      );
      final warehouseLabel = warehouseRows.isEmpty
          ? 'المخزن'
          : (warehouseRows.first['type'] == 'main'
              ? 'المخزن الرئيسي'
              : 'عهدة المندوب');

      await _mergeAndValidateWarehouseStock(
        txn,
        warehouseId: warehouseId,
        lines: items
            .map((e) => (productId: e.productId, qtyPieces: e.qtyPieces))
            .toList(),
        warehouseLabel: warehouseLabel,
      );

      await txn.insert('sales_invoices', {
        'id': invoiceId,
        'invoice_no': invoiceNo.trim(),
        'customer_id': customerId,
        'warehouse_id': warehouseId,
        'created_by': createdBy,
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        'created_at': nowIso,
      });

      for (final line in items) {
        await txn.insert('sales_items', {
          'id': _uuid.v4(),
          'invoice_id': invoiceId,
          'product_id': line.productId,
          'qty_pieces': line.qtyPieces,
          'unit_price': line.unitPrice,
        });

        await txn.rawUpdate(
          '''
          UPDATE stock_balances
          SET quantity_pieces = quantity_pieces - ?
          WHERE warehouse_id = ? AND product_id = ?
          ''',
          [line.qtyPieces, warehouseId, line.productId],
        );

        await txn.insert('stock_movements', {
          'id': _uuid.v4(),
          'warehouse_id': warehouseId,
          'product_id': line.productId,
          'movement_type': 'sale',
          'qty_pieces': -line.qtyPieces,
          'ref_id': invoiceId,
          'created_by': createdBy,
          'notes': 'فاتورة مبيعات ${invoiceNo.trim()}',
          'created_at': nowIso,
        });
      }

      await txn.insert('customer_ledger', {
        'id': _uuid.v4(),
        'customer_id': customerId,
        'entry_type': 'invoice',
        'amount': totalAmount,
        'payment_method': null,
        'ref_id': invoiceId,
        'collected_by_user_id': createdBy,
        'notes': 'فاتورة مبيعات ${invoiceNo.trim()}',
        'created_at': nowIso,
      });

      if (paidAmount > 0) {
        await txn.insert('customer_ledger', {
          'id': _uuid.v4(),
          'customer_id': customerId,
          'entry_type': 'payment',
          'amount': paidAmount,
          'payment_method': paymentMethod,
          'ref_id': invoiceId,
          'collected_by_user_id': createdBy,
          'notes': 'دفعة عند التسليم (${invoiceNo.trim()})',
          'created_at': DateTime.now()
              .add(const Duration(milliseconds: 1))
              .toIso8601String(),
        });
      }
    });

    return invoiceId;
  }

  Future<List<CustomerBalanceSummary>> getCustomerBalances() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT
        c.id,
        c.name,
        COALESCE(c.phone, '') AS phone,
        COALESCE(c.address, '') AS address,
        COALESCE(SUM(CASE WHEN cl.entry_type = 'invoice' THEN cl.amount ELSE 0 END), 0.0) AS total_invoiced,
        COALESCE(SUM(CASE WHEN cl.entry_type = 'payment' THEN cl.amount ELSE 0 END), 0.0) AS total_paid,
        COALESCE(SUM(CASE WHEN cl.entry_type = 'return' THEN cl.amount ELSE 0 END), 0.0) AS total_returned
      FROM customers c
      LEFT JOIN customer_ledger cl ON cl.customer_id = c.id
      GROUP BY c.id
      ORDER BY (total_invoiced - total_paid - total_returned) DESC, c.name ASC
    ''');

    return rows.map((row) {
      return CustomerBalanceSummary(
        id: row['id'] as String,
        name: row['name'] as String,
        phone: row['phone'] as String,
        address: row['address'] as String,
        totalInvoiced: (row['total_invoiced'] as num).toDouble(),
        totalPaid: (row['total_paid'] as num).toDouble(),
        totalReturned: (row['total_returned'] as num).toDouble(),
      );
    }).toList();
  }

  Future<Customer> upsertCustomer({
    String? id,
    required String name,
    String? phone,
    String? address,
    String? notes,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('اسم العميل مطلوب.');
    }

    final db = await database;
    final customerId = id ?? _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();

    return db.transaction((txn) async {
      if (id == null) {
        final data = <String, Object?>{
          'id': customerId,
          'name': cleanName,
          'phone': phone?.trim().isEmpty ?? true ? null : phone!.trim(),
          'address': address?.trim().isEmpty ?? true ? null : address!.trim(),
          'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
          'created_at': nowIso,
        };
        await txn.insert('customers', data);
        return Customer.fromMap(data);
      } else {
        await txn.update(
          'customers',
          {
            'name': cleanName,
            'phone': phone?.trim().isEmpty ?? true ? null : phone!.trim(),
            'address': address?.trim().isEmpty ?? true ? null : address!.trim(),
            'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        final rows = await txn.query(
          'customers',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        return Customer.fromMap(rows.first);
      }
    });
  }

  Future<CustomerStatement> getCustomerStatement(String customerId) async {
    final db = await database;
    final custRows = await db.query(
      'customers',
      where: 'id = ?',
      whereArgs: [customerId],
      limit: 1,
    );
    if (custRows.isEmpty) {
      throw StateError('العميل غير موجود.');
    }
    final customer = Customer.fromMap(custRows.first);

    final ledgerRows = await db.rawQuery('''
      SELECT
        cl.*,
        COALESCE(u.name, 'النظام') AS collector_name,
        si.invoice_no AS invoice_no
      FROM customer_ledger cl
      LEFT JOIN users u ON u.id = cl.collected_by_user_id
      LEFT JOIN sales_invoices si ON si.id = cl.ref_id
      WHERE cl.customer_id = ?
      ORDER BY cl.created_at ASC, cl.rowid ASC
    ''', [customerId]);

    double totalInvoiced = 0;
    double totalPaid = 0;
    double totalReturned = 0;
    double running = 0;
    final entries = <CustomerLedgerStatementEntry>[];

    for (final row in ledgerRows) {
      final entryType = row['entry_type'] as String;
      final amount = (row['amount'] as num).toDouble();
      if (entryType == 'invoice') {
        totalInvoiced += amount;
        running += amount;
      } else if (entryType == 'payment') {
        totalPaid += amount;
        running -= amount;
      } else if (entryType == 'return') {
        totalReturned += amount;
        running -= amount;
      }

      entries.add(
        CustomerLedgerStatementEntry(
          id: row['id'] as String,
          customerId: customerId,
          entryType: entryType,
          amount: amount,
          paymentMethod: row['payment_method'] as String?,
          refId: row['ref_id'] as String?,
          invoiceNo: row['invoice_no'] as String?,
          collectedByUserId: row['collected_by_user_id'] as String,
          collectorName: row['collector_name'] as String,
          notes: (row['notes'] as String?) ?? '',
          createdAt: DateTime.parse(row['created_at'] as String),
          runningBalance: running,
        ),
      );
    }

    return CustomerStatement(
      customer: customer,
      summary: CustomerBalanceSummary(
        id: customer.id,
        name: customer.name,
        phone: customer.phone,
        address: customer.address,
        totalInvoiced: totalInvoiced,
        totalPaid: totalPaid,
        totalReturned: totalReturned,
      ),
      entries: entries,
    );
  }

  Future<String> recordCustomerPayment({
    required String customerId,
    required double amount,
    required String paymentMethod,
    required String collectedByUserId,
    DateTime? date,
    String? notes,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('مبلغ التحصيل يجب أن يكون أكبر من صفر.');
    }

    final db = await database;
    final id = _uuid.v4();
    final whenIso = (date ?? DateTime.now()).toIso8601String();

    await db.transaction((txn) async {
      await txn.insert('customer_ledger', {
        'id': id,
        'customer_id': customerId,
        'entry_type': 'payment',
        'amount': amount,
        'payment_method': paymentMethod,
        'ref_id': null,
        'collected_by_user_id': collectedByUserId,
        'notes': notes?.trim().isEmpty ?? true ? 'سند تحصيل دفعة' : notes!.trim(),
        'created_at': whenIso,
      });
    });

    return id;
  }

  Future<RepActivitySummary> getRepActivitySummary(String repUserId) async {
    final db = await database;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day).toIso8601String();

    final todaySalesRows = await db.rawQuery('''
      SELECT
        COUNT(*) AS cnt,
        COALESCE(SUM(total_amount), 0.0) AS total_sales
      FROM sales_invoices
      WHERE created_by = ? AND created_at >= ?
    ''', [repUserId, startOfToday]);

    final todaySalesCount = (todaySalesRows.first['cnt'] as num).toInt();
    final todaySalesTotal =
        (todaySalesRows.first['total_sales'] as num).toDouble();

    final todayPaymentRows = await db.rawQuery('''
      SELECT
        cl.id,
        c.name AS customer_name,
        COALESCE(u.name, 'المندوب') AS collector_name,
        cl.amount,
        cl.payment_method,
        COALESCE(cl.notes, '') AS notes,
        cl.created_at
      FROM customer_ledger cl
      INNER JOIN customers c ON c.id = cl.customer_id
      LEFT JOIN users u ON u.id = cl.collected_by_user_id
      WHERE cl.entry_type = 'payment'
        AND cl.collected_by_user_id = ?
        AND cl.created_at >= ?
      ORDER BY cl.created_at DESC
    ''', [repUserId, startOfToday]);

    double cash = 0;
    double transfer = 0;
    double wallet = 0;
    final todayCollections = <RecentPaymentItem>[];

    for (final row in todayPaymentRows) {
      final amount = (row['amount'] as num).toDouble();
      final method = row['payment_method'] as String?;
      if (method == 'transfer') {
        transfer += amount;
      } else if (method == 'wallet') {
        wallet += amount;
      } else {
        cash += amount;
      }

      todayCollections.add(
        RecentPaymentItem(
          id: row['id'] as String,
          customerName: row['customer_name'] as String,
          collectorName: row['collector_name'] as String,
          amount: amount,
          paymentMethod: method,
          notes: row['notes'] as String,
          createdAt: DateTime.parse(row['created_at'] as String),
        ),
      );
    }

    final recentSales =
        await getSalesInvoices(createdByUserId: repUserId, limit: 20);
    final recentVouchers = await getDispatchVouchers(repUserId: repUserId);

    return RepActivitySummary(
      todaySalesCount: todaySalesCount,
      todaySalesTotal: todaySalesTotal,
      todayCollectedTotal: cash + transfer + wallet,
      todayCashCollected: cash,
      todayTransferCollected: transfer,
      todayWalletCollected: wallet,
      todayCollections: todayCollections,
      recentSales: recentSales,
      recentVouchers: recentVouchers,
    );
  }

  Future<AppUser> upsertRepUser({
    String? id,
    required String name,
    required String phone,
    String pin = '0000',
    bool isActive = true,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('اسم المندوب مطلوب.');
    }

    final db = await database;
    final userId = id ?? _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();
    final cleanPin = pin.trim().isEmpty ? '0000' : pin.trim();

    return db.transaction((txn) async {
      if (id == null) {
        final userData = <String, Object?>{
          'id': userId,
          'name': cleanName,
          'phone': phone.trim(),
          'role': 'rep',
          'pin': cleanPin,
          'is_active': isActive ? 1 : 0,
          'created_at': nowIso,
        };
        await txn.insert('users', userData);
        await txn.insert('warehouses', {
          'id': _uuid.v4(),
          'name': 'عهدة: $cleanName',
          'type': 'rep',
          'owner_user_id': userId,
        });
        return AppUser.fromMap(userData);
      } else {
        await txn.update(
          'users',
          {
            'name': cleanName,
            'phone': phone.trim(),
            'pin': cleanPin,
            'is_active': isActive ? 1 : 0,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        await txn.update(
          'warehouses',
          {'name': 'عهدة: $cleanName'},
          where: "owner_user_id = ? AND type = 'rep'",
          whereArgs: [id],
        );
        final rows = await txn.query(
          'users',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        return AppUser.fromMap(rows.first);
      }
    });
  }

  Future<String> getDatabaseFilePath() async {
    if (customPath != null) return customPath!;
    final dir = await getApplicationSupportDirectory();
    return p.join(dir.path, _dbFileName);
  }

  Future<Directory> getBackupsDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    final backupsDir = Directory(p.join(docs.path, 'raseed_backups'));
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    return backupsDir;
  }

  Future<String> exportBackup({String? targetFilePath}) async {
    await database;
    final dbPath = await getDatabaseFilePath();
    if (dbPath == ':memory:') {
      throw StateError('لا يمكن نسخ قاعدة البيانات المؤقتة.');
    }

    final String destPath;
    if (targetFilePath != null && targetFilePath.trim().isNotEmpty) {
      destPath = targetFilePath.trim();
    } else {
      final backupsDir = await getBackupsDirectory();
      final ts = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      destPath = p.join(backupsDir.path, 'raseed_backup_$ts.db');
    }

    final sourceFile = File(dbPath);
    if (!await sourceFile.exists()) {
      throw StateError('ملف قاعدة البيانات غير موجود.');
    }
    final destParent = Directory(p.dirname(destPath));
    if (!await destParent.exists()) {
      await destParent.create(recursive: true);
    }
    await sourceFile.copy(destPath);
    return destPath;
  }

  Future<List<File>> listBackups() async {
    final dir = await getBackupsDirectory();
    final entities = await dir.list().toList();
    final files = entities
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.db'))
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<void> restoreBackup(String sourceFilePath) async {
    final cleanSource = sourceFilePath.trim();
    final sourceFile = File(cleanSource);
    if (!await sourceFile.exists()) {
      throw ArgumentError('ملف النسخة الاحتياطية غير موجود: $cleanSource');
    }

    final dbPath = await getDatabaseFilePath();
    if (dbPath == ':memory:') {
      throw StateError('لا يمكن استعادة قاعدة البيانات المؤقتة.');
    }

    // Validate SQLite integrity & required schema tables before replacing live DB
    ensurePlatformFactoryInitialized();
    final factory = customFactory ?? databaseFactory;
    final probe = await factory.openDatabase(
      cleanSource,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      final tables = await probe.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames =
          tables.map((r) => (r['name'] as String?) ?? '').toSet();
      if (!tableNames.containsAll({'users', 'products', 'warehouses'})) {
        throw ArgumentError('ملف النسخة الاحتياطية غير صالح لتطبيق رصيد.');
      }
    } finally {
      await probe.close();
    }

    await close();
    await sourceFile.copy(dbPath);
    await database;
  }
}
