import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erp_ji/core/app_state.dart';
import 'package:erp_ji/core/db.dart';
import 'package:erp_ji/core/report_data.dart';
import 'package:erp_ji/core/store.dart';
import 'package:erp_ji/core/util.dart';
import 'package:erp_ji/screens/dashboard.dart';
import 'package:erp_ji/screens/forms.dart';
import 'package:erp_ji/screens/notifications_screen.dart';
import 'package:erp_ji/screens/reports_screen.dart';
import 'package:erp_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tCustomer: {"name": "Sample name", "mobile": "9000000001", "email": "sample@example.com", "address": "Sample address", "gstin": "29ABCDE1234F1Z5", "creditLimit": "100"},
    tVendor: {"name": "Sample name", "mobile": "9000000001", "email": "sample@example.com", "address": "Sample address", "gstin": "29ABCDE1234F1Z5"},
    tItem: {"name": "Sample name", "code": "Sample code", "category": "Sample category", "unit": "Piece", "price": "100", "taxPct": "0", "stock": "2", "reorderLevel": "2", "expiry": "2026-12-05", "hsn": "Sample hsn / sac"},
    tMove: {"moveDate": "2026-11-25", "kind": "Sale", "qty": "2", "batch": "Sample batch", "note": "Sample note"},
    tSorder: {"orderDate": "2026-11-25", "deliveryDate": "2026-11-25", "items": "Sample note", "amount": "100", "discount": "100", "status": "Draft"},
    tPorder: {"orderDate": "2026-11-25", "expectedDate": "2026-11-25", "items": "Sample note", "amount": "100", "status": "Draft"},
    tInvoice: {"invDate": "2026-11-25", "dueDate": "2026-12-05", "items": "Sample note", "amount": "100", "discount": "100", "taxPct": "0", "total": "100", "paid": "100", "balance": "100", "status": "Unpaid"},
    tReceipt: {"payDate": "2026-11-25", "amount": "100", "mode": "Cash", "reference": "Sample reference", "note": "Sample note"},
    tBill: {"billDate": "2026-11-25", "dueDate": "2026-12-05", "items": "Sample note", "amount": "100", "discount": "100", "taxPct": "0", "total": "100", "paid": "100", "balance": "100", "status": "Unpaid"},
    tVpay: {"payDate": "2026-11-25", "amount": "100", "mode": "Cash", "reference": "Sample reference", "note": "Sample note"},
    tWorkorder: {"product": "Sample product", "bom": "Sample note", "qty": "2", "startDate": "2026-11-25", "dueDate": "2026-12-05", "cost": "100", "status": "Planned"},
    tVoucher: {"voucherDate": "2026-11-25", "kind": "Receipt", "account": "Sample account", "amount": "100", "narration": "Sample narration"},
    tEmployee: {"name": "Sample name", "designation": "Sample designation", "department": "Sample department", "mobile": "9000000001", "joinDate": "2026-11-25", "salary": "100"},
    tLeave: {"fromDate": "2026-11-25", "toDate": "2026-12-05", "reason": "Sample reason", "status": "Requested"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });
  test('customer: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tCustomer]!);
    final d = await customerBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('vendor: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tVendor]!);
    final d = await vendorBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('item: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tItem]!);
    final d = await itemBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('move: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tMove]!);
    final d = await moveBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('sorder: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tSorder]!);
    final d = await sorderBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('invoice: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tInvoice]!);
    final d = await invoiceBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('receipt: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tReceipt]!);
    final d = await receiptBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('bill: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tBill]!);
    final d = await billBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('vpay: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tVpay]!);
    final d = await vpayBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('voucher: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tVoucher]!);
    final d = await voucherBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('employee: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tEmployee]!);
    final d = await employeeBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('leave: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tLeave]!);
    final d = await leaveBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
}
