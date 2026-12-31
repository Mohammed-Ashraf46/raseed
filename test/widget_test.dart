import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:raseed/core/providers/app_providers.dart';
import 'package:raseed/core/utils/stock_formatter.dart';
import 'package:raseed/data/db/app_database.dart';
import 'package:raseed/data/models/app_models.dart';
import 'package:raseed/data/repositories/local_raseed_repository.dart';
import 'package:raseed/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  sqfliteFfiInit();
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  group('StockFormatter & Carton/Piece conversions', () {
    test('formats zero, singular, dual, plural, cartons and pieces', () {
      expect(StockFormatter.format(0, 12), '0 قطعة');
      expect(StockFormatter.format(1, 12), 'قطعة واحدة');
      expect(StockFormatter.format(2, 12), 'قطعتان');
      expect(StockFormatter.format(7, 12), '7 قطع');
      expect(StockFormatter.format(60, 12), '5 كرتونة');
      expect(StockFormatter.format(40, 12), '3 كرتونة و 4 قطع');
      expect(StockFormatter.format(12, 12), 'كرتونة واحدة');
      expect(StockFormatter.format(24, 12), 'كرتونتان');
      expect(StockFormatter.format(5, 1), '5 قطع');
      expect(StockFormatter.format(-15, 12), '-كرتونة واحدة و 3 قطع');
      expect(StockFormatter.formatCurrency(1250.5), '1,250.50 ج.م');
      expect(StockFormatter.formatCount(1500), '1,500');
    });
  });

  group('AppDatabase & Repository Phase 1-4 atomic operations', () {
    test('seeds realistic demo data and computes KPI summary', () async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);
      final repo = LocalRaseedRepository(db);

      final users = await repo.getUsers();
      expect(users.length, 3);
      expect(users.where((u) => u.role == UserRole.admin).length, 1);
      expect(users.where((u) => u.role == UserRole.rep).length, 2);

      final mainWarehouse = await db.getMainWarehouse();
      expect(mainWarehouse, isNotNull);
      expect(mainWarehouse!.name, 'المخزن الرئيسي');

      final summary = await repo.getDashboardSummary();
      expect(summary.totalProductsCount, 8);
      expect(summary.lowStockCount, 2);
      expect(summary.totalRepCustodyPieces, 88);
      expect(summary.totalRepCustodyValue, greaterThan(0));
      expect(summary.totalCustomerReceivables, closeTo(4424.0, 0.01));
    });

    test('validates barcode uniqueness and detects unit vs carton barcode',
        () async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);
      final repo = LocalRaseedRepository(db);

      final unitLookup = await repo.findProductByBarcodeOrCode('6221001001011');
      expect(unitLookup, isNotNull);
      expect(unitLookup!.isCartonBarcode, isFalse);

      final cartonLookup =
          await repo.findProductByBarcodeOrCode('6221001001019');
      expect(cartonLookup, isNotNull);
      expect(cartonLookup!.isCartonBarcode, isTrue);

      await expectLater(
        repo.upsertProduct(
          code: 'PRD-999',
          name: 'صنف مكرر',
          category: 'عام',
          unitBarcode: '6221001001019',
          piecesPerCarton: 10,
          buyPrice: 10,
          sellPrice: 12,
          minStockPieces: 5,
        ),
        throwsArgumentError,
      );

      final created = await repo.upsertProduct(
        code: 'PRD-109',
        name: 'عصير طبيعي 1 لتر',
        category: 'مشروبات',
        unitBarcode: '6221001001097',
        cartonBarcode: '6221001001095',
        piecesPerCarton: 12,
        buyPrice: 20,
        sellPrice: 25,
        minStockPieces: 12,
      );
      expect(created.code, 'PRD-109');
    });

    test('creates atomic purchase invoice and applies stock adjustment',
        () async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);
      final repo = LocalRaseedRepository(db);

      final users = await repo.getUsers();
      final admin = users.firstWhere((u) => u.role == UserRole.admin);
      final productsBefore = await repo.getProductsWithStock();
      final target =
          productsBefore.firstWhere((p) => p.product.code == 'PRD-103');
      final initialMain = target.mainStockPieces;

      await repo.createPurchaseInvoice(
        invoiceNo: 'PUR-2026-002',
        supplierName: 'مورد الشاي',
        createdBy: admin.id,
        items: [
          NewPurchaseLineInput(
            productId: target.product.id,
            qtyPieces: 48,
            unitCost: 48.0,
            inputUnit: 'carton',
          ),
        ],
      );

      final afterPurchase = await repo.getProductDetailsById(target.product.id);
      expect(afterPurchase!.mainStockPieces, initialMain + 48);

      final delta = await repo.applyStockAdjustment(
        productId: target.product.id,
        actualMainPieces: initialMain + 40,
        createdBy: admin.id,
        notes: 'جرد فعلي',
      );
      expect(delta, -8);

      final afterAudit = await repo.getProductDetailsById(target.product.id);
      expect(afterAudit!.mainStockPieces, initialMain + 40);
    });

    test(
        'dispatches to rep, prevents over-dispatch, confirms, sells, returns & tracks ledger',
        () async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);
      final repo = LocalRaseedRepository(db);

      final users = await repo.getUsers();
      final admin = users.firstWhere((u) => u.role == UserRole.admin);
      final rep2 = users.where((u) => u.role == UserRole.rep).last;
      final products = await repo.getProductsWithStock();
      final oil = products.firstWhere((p) => p.product.code == 'PRD-101');
      final mainBefore = oil.mainStockPieces;

      await expectLater(
        repo.createDispatchVoucher(
          voucherNo: 'DSP-2026-999',
          repUserId: rep2.id,
          createdBy: admin.id,
          items: [
            NewDispatchLineInput(
              productId: oil.product.id,
              qtyPieces: mainBefore + 50,
            ),
          ],
        ),
        throwsArgumentError,
      );

      final voucherId = await repo.createDispatchVoucher(
        voucherNo: 'DSP-2026-002',
        repUserId: rep2.id,
        createdBy: admin.id,
        items: [
          NewDispatchLineInput(productId: oil.product.id, qtyPieces: 24),
        ],
      );

      final afterDispatchMain = await repo.getProductDetailsById(oil.product.id);
      expect(afterDispatchMain!.mainStockPieces, mainBefore - 24);
      final pending =
          await repo.getDispatchVouchers(repUserId: rep2.id, status: 'pending');
      expect(pending.length, 1);

      await repo.confirmDispatchVoucher(
        voucherId: voucherId,
        repUserId: rep2.id,
      );
      final rep2Warehouse = await db.getRepWarehouse(rep2.id);
      final rep2Stock = await repo.getRepCustodyStock(rep2.id);
      expect(rep2Stock.first.quantityPieces, 24);

      final customers = await repo.getCustomerBalances();
      final customer = customers.first;
      final beforeDue = customer.balanceDue;

      await expectLater(
        repo.createSalesInvoice(
          invoiceNo: 'SAL-2026-999',
          customerId: customer.id,
          warehouseId: rep2Warehouse!.id,
          createdBy: rep2.id,
          paidAmount: 0,
          items: [
            NewSaleLineInput(
              productId: oil.product.id,
              qtyPieces: 30,
              unitPrice: oil.product.sellPrice,
            ),
          ],
        ),
        throwsArgumentError,
      );

      await repo.createSalesInvoice(
        invoiceNo: 'SAL-2026-005',
        customerId: customer.id,
        warehouseId: rep2Warehouse.id,
        createdBy: rep2.id,
        paidAmount: 300,
        paymentMethod: 'cash',
        items: [
          NewSaleLineInput(
            productId: oil.product.id,
            qtyPieces: 10,
            unitPrice: 76.0,
          ),
        ],
      );

      await repo.createRepReturnVoucher(
        voucherNo: 'RET-2026-001',
        repUserId: rep2.id,
        createdBy: admin.id,
        items: [
          NewDispatchLineInput(productId: oil.product.id, qtyPieces: 4),
        ],
      );

      final breakdown = await repo.getRepCustodyBreakdown(rep2.id);
      expect(breakdown.length, 1);
      expect(breakdown.first.dispatchedPieces, 24);
      expect(breakdown.first.soldPieces, 10);
      expect(breakdown.first.returnedPieces, 4);
      expect(breakdown.first.remainingPieces, 10);

      final mainAfterReturn = await repo.getProductDetailsById(oil.product.id);
      expect(mainAfterReturn!.mainStockPieces, mainBefore - 20);

      await repo.recordCustomerPayment(
        customerId: customer.id,
        amount: 160,
        paymentMethod: 'wallet',
        collectedByUserId: rep2.id,
      );
      final statement = await repo.getCustomerStatement(customer.id);
      expect(statement.summary.balanceDue, closeTo(beforeDue + 300.0, 0.01));
      expect(
        statement.entries.last.runningBalance,
        closeTo(beforeDue + 300.0, 0.01),
      );

      final activity = await repo.getRepActivitySummary(rep2.id);
      expect(activity.todaySalesCount, 1);
      expect(activity.todaySalesTotal, closeTo(760.0, 0.01));
      expect(activity.todayCashCollected, closeTo(300.0, 0.01));
      expect(activity.todayWalletCollected, closeTo(160.0, 0.01));
      expect(activity.todayCollectedTotal, closeTo(460.0, 0.01));
    });

    test('creates new rep with automatic sub-warehouse and supports backup/restore',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('raseed_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final dbPath = p.join(tempDir.path, 'live.db');
      final backupPath = p.join(tempDir.path, 'backup.db');
      final db = AppDatabase.forTesting(
        path: dbPath,
        factory: databaseFactoryFfiNoIsolate,
      );
      addTearDown(db.close);

      final initialUsers = await db.getUsers();
      expect(initialUsers.length, 3);

      // Export backup before adding a rep
      await db.exportBackup(targetFilePath: backupPath);
      expect(await File(backupPath).exists(), isTrue);

      // Add a new rep -> auto creates rep warehouse
      final newRep = await db.upsertRepUser(
        name: 'طارق فوزي',
        phone: '01011223344',
        pin: '3333',
      );
      final repWarehouse = await db.getRepWarehouse(newRep.id);
      expect(repWarehouse, isNotNull);
      expect(repWarehouse!.name, 'عهدة: طارق فوزي');
      expect((await db.getUsers()).length, 4);

      // Restore backup -> count returns to 3
      await db.restoreBackup(backupPath);
      expect((await db.getUsers()).length, 3);
    });
  });

  group('Responsive AdaptiveShell & Settings UI', () {
    Future<void> pumpRaseedAtSize(
      WidgetTester tester,
      Size size,
      AppDatabase testDb,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(testDb),
          ],
          child: const RaseedApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
        'renders mobile (360px) across all Admin/Rep tabs and Settings with zero overflow',
        (tester) async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);

      await pumpRaseedAtSize(tester, const Size(360, 740), db);

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('إجمالي الأصناف'), findsOneWidget);

      // Open Settings from AppBar
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(find.text('الإعدادات والنسخ الاحتياطي'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Admin tabs
      for (final tab in ['الأصناف', 'المشتريات', 'العُهد والصرف', 'العملاء']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
      }

      // Switch to Rep 1 (خالد العتيبي)
      await tester.tap(find.byIcon(Icons.swap_horiz_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خالد العتيبي').last);
      await tester.pumpAndSettle();

      expect(find.text('عهدة المندوب: خالد العتيبي'), findsOneWidget);

      // Rep tabs
      for (final tab in ['البيع والتحصيل', 'العملاء', 'حركاتي']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
      }

      expect(tester.takeException(), isNull);
    });

    testWidgets('renders tablet (768px) with NavigationRail', (tester) async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);

      await pumpRaseedAtSize(tester, const Size(768, 1024), db);

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('إجمالي الأصناف'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'renders desktop (1280px), opens Customer Statement & records payment',
        (tester) async {
      final db = AppDatabase.forTesting(factory: databaseFactoryFfiNoIsolate);
      addTearDown(db.close);

      await pumpRaseedAtSize(tester, const Size(1280, 800), db);

      expect(find.text('فحص سريع'), findsOneWidget);

      await tester.tap(find.text('العملاء'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('هايبر الصفوة'));
      await tester.pumpAndSettle();

      expect(find.text('كشف حساب العميل'), findsOneWidget);
      expect(find.text('إجمالي المسحوبات'), findsOneWidget);

      await tester.tap(find.text('تسجيل دفعة جديدة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد التحصيل'));
      await tester.pumpAndSettle();

      expect(find.text('تم تسجيل الدفعة بنجاح.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
