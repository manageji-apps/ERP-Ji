import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Customers', 'Vendors', 'Items and stock', 'Overdue items and stock', 'Stock movements', 'Sales orders', 'Sales orders by status', 'Overdue sales orders', 'Purchase orders', 'Purchase orders by status', 'Purchase orders by vendor', 'Overdue purchase orders', 'Sales invoices', 'Sales invoices by status', 'Sales invoices by customer', 'Overdue sales invoices', 'Receipts'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Customers':
      final rows = [for (final x in await Store.sorted(tCustomer)) if (true) [x.s('name'), x.s('mobile'), x.s('email'), x.s('address'), x.s('gstin'), x.s('creditLimit')]];
      return ReportTable(name, ['Name', 'Mobile', 'Email', 'Address', 'GSTIN', 'Credit limit'], rows, notes: []);
    case 'Vendors':
      final rows = [for (final x in await Store.sorted(tVendor)) if (true) [x.s('name'), x.s('mobile'), x.s('email'), x.s('address'), x.s('gstin')]];
      return ReportTable(name, ['Name', 'Mobile', 'Email', 'Address', 'GSTIN'], rows, notes: []);
    case 'Items and stock':
      final rows = [for (final x in await Store.sorted(tItem)) if (r.has(x.s('expiry'))) [x.s('name'), x.s('code'), x.s('category'), x.s('unit'), x.s('price'), x.s('taxPct')]];
      return ReportTable(name, ['Name', 'Code', 'Category', 'Unit', 'Price', 'Tax %'], rows, notes: []);
    case 'Overdue items and stock':
      final rows = [for (final x in await Store.sorted(tItem)) if (r.has(x.s('expiry')) && (itemAlert(x) == 3)) [x.s('name'), x.s('code'), x.s('category'), x.s('unit'), x.s('price'), x.s('taxPct')]];
      return ReportTable(name, ['Name', 'Code', 'Category', 'Unit', 'Price', 'Tax %'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Stock movements':
      final rows = [for (final x in await Store.sorted(tMove)) if (r.has(x.s('moveDate'))) [x.s('itemName'), d(x, 'moveDate'), x.s('kind'), x.s('qty'), x.s('batch'), x.s('note')]];
      return ReportTable(name, ['Item', 'Move date', 'Kind', 'Qty', 'Batch', 'Note'], rows, notes: []);
    case 'Sales orders':
      final rows = [for (final x in await Store.sorted(tSorder)) if (r.has(x.s('orderDate'))) [x.s('no'), x.s('customerName'), d(x, 'orderDate'), d(x, 'deliveryDate'), x.s('amount'), x.s('discount'), x.s('status')]];
      return ReportTable(name, ['No', 'Customer', 'Order date', 'Delivery date', 'Amount', 'Discount', 'Status'], rows, notes: []);
    case 'Sales orders by status':
      final rs = [for (final x in await Store.list(tSorder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue sales orders':
      final rows = [for (final x in await Store.sorted(tSorder)) if (r.has(x.s('orderDate')) && (sorderAlert(x) == 3)) [x.s('no'), x.s('customerName'), d(x, 'orderDate'), d(x, 'deliveryDate'), x.s('amount'), x.s('discount'), x.s('status')]];
      return ReportTable(name, ['No', 'Customer', 'Order date', 'Delivery date', 'Amount', 'Discount', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Purchase orders':
      final rows = [for (final x in await Store.sorted(tPorder)) if (r.has(x.s('orderDate'))) [x.s('no'), x.s('vendorName'), d(x, 'orderDate'), d(x, 'expectedDate'), x.s('amount'), x.s('status')]];
      return ReportTable(name, ['No', 'Vendor', 'Order date', 'Expected date', 'Amount', 'Status'], rows, notes: []);
    case 'Purchase orders by status':
      final rs = [for (final x in await Store.list(tPorder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Purchase orders by vendor':
      final rs = [for (final x in await Store.list(tPorder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('vendorName').isEmpty ? '(none)' : x.s('vendorName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('amount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Vendor', 'Count', 'Amount'], rows, notes: [r.label]);
    case 'Overdue purchase orders':
      final rows = [for (final x in await Store.sorted(tPorder)) if (r.has(x.s('orderDate')) && (porderAlert(x) == 3)) [x.s('no'), x.s('vendorName'), d(x, 'orderDate'), d(x, 'expectedDate'), x.s('amount'), x.s('status')]];
      return ReportTable(name, ['No', 'Vendor', 'Order date', 'Expected date', 'Amount', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Sales invoices':
      final rows = [for (final x in await Store.sorted(tInvoice)) if (r.has(x.s('invDate'))) [x.s('no'), x.s('customerName'), d(x, 'invDate'), d(x, 'dueDate'), x.s('amount'), x.s('discount'), x.s('taxPct')]];
      return ReportTable(name, ['No', 'Customer', 'Inv date', 'Due date', 'Amount', 'Discount', 'Tax %'], rows, notes: []);
    case 'Sales invoices by status':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Sales invoices by customer':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('customerName').isEmpty ? '(none)' : x.s('customerName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Customer', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Overdue sales invoices':
      final rows = [for (final x in await Store.sorted(tInvoice)) if (r.has(x.s('invDate')) && (invoiceAlert(x) == 3)) [x.s('no'), x.s('customerName'), d(x, 'invDate'), d(x, 'dueDate'), x.s('amount'), x.s('discount'), x.s('taxPct')]];
      return ReportTable(name, ['No', 'Customer', 'Inv date', 'Due date', 'Amount', 'Discount', 'Tax %'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Receipts':
      final rows = [for (final x in await Store.sorted(tReceipt)) if (r.has(x.s('payDate'))) [x.s('no'), x.s('invoiceName'), d(x, 'payDate'), x.s('amount'), x.s('mode'), x.s('reference'), x.s('note')]];
      return ReportTable(name, ['No', 'Sales invoice', 'Pay date', 'Amount', 'Mode', 'Reference', 'Note'], rows, notes: []);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
