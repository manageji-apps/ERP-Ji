import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tCustomer = 'customer';
const tVendor = 'vendor';
const tItem = 'item';
const tMove = 'move';
const tSorder = 'sorder';
const tPorder = 'porder';
const tInvoice = 'invoice';
const tReceipt = 'receipt';
const tBill = 'bill';
const tVpay = 'vpay';
const tWorkorder = 'workorder';
const tVoucher = 'voucher';
const tEmployee = 'employee';
const tLeave = 'leave';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tCustomer, tVendor, tItem, tMove, tSorder, tPorder, tInvoice, tReceipt, tBill, tVpay, tWorkorder, tVoucher, tEmployee, tLeave, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tCustomer, tVendor, tItem, tWorkorder, tVoucher, tEmployee};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const itemUnit = ['Piece', 'Kg', 'Litre', 'Pack', 'Box', 'Metre'];
const moveKind = ['Purchase', 'Sale', 'Production in', 'Production out', 'Return in', 'Return out', 'Damage', 'Count gain', 'Count loss'];
const sorderStatus = ['Draft', 'Confirmed', 'Delivered', 'Invoiced', 'Cancelled'];
const porderStatus = ['Draft', 'Approved', 'Received', 'Cancelled'];
const invoiceStatus = ['Unpaid', 'Part paid', 'Paid'];
const receiptMode = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Cheque', 'Other'];
const billStatus = ['Unpaid', 'Part paid', 'Paid'];
const vpayMode = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Cheque', 'Other'];
const workorderStatus = ['Planned', 'In progress', 'Completed', 'Cancelled'];
const voucherKind = ['Receipt', 'Payment', 'Journal', 'Contra'];
const leaveStatus = ['Requested', 'Approved', 'Rejected'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specCustomer = Spec(
  type: tCustomer, title: 'Customer', plural: 'Customers', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('email', 'Email', FT.email),
    Fld('address', 'Address', FT.text),
    Fld('gstin', 'GSTIN', FT.text),
    Fld('creditLimit', 'Credit limit', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('mobile'), r.s('email'), r.s('address')]),
  beforeSave: customerBefore,
);

final specVendor = Spec(
  type: tVendor, title: 'Vendor', plural: 'Vendors', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('email', 'Email', FT.email),
    Fld('address', 'Address', FT.text),
    Fld('gstin', 'GSTIN', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('mobile'), r.s('email'), r.s('address')]),
  beforeSave: vendorBefore,
);

final specItem = Spec(
  type: tItem, title: 'Item', plural: 'Items and stock', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('category', 'Category', FT.text),
    Fld('unit', 'Unit', FT.choice, opts: itemUnit, def: 'Piece'),
    Fld('price', 'Price', FT.money),
    Fld('taxPct', 'Tax %', FT.number, def: '0'),
    Fld('stock', 'Stock', FT.number),
    Fld('reorderLevel', 'Reorder level', FT.number),
    Fld('expiry', 'Expiry', FT.date),
    Fld('hsn', 'HSN / SAC', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('category'), (r.s('price').isEmpty ? '' : money(num_(r, 'price'))), r.s('stock')]),
  dateKey: 'expiry',
  descending: true,
  alert: (r) => itemAlert(r),
  beforeSave: itemBefore,
  children: [ChildDef(tMove, 'itemId', 'Stock movements')],
);

final specMove = Spec(
  type: tMove, title: 'Stock movement', plural: 'Stock movements', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('itemId', 'Item', FT.ref, ref: tItem, req: true),
    Fld('moveDate', 'Move date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: moveKind, def: 'Sale'),
    Fld('qty', 'Qty', FT.number, req: true),
    Fld('batch', 'Batch', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('itemName'), r.s('kind'), r.s('qty')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('moveDate')), r.s('batch')]),
  dateKey: 'moveDate',
  descending: true,
  beforeSave: moveBefore,
  afterSave: moveAfter,
);

final specSorder = Spec(
  type: tSorder, title: 'Sales order', plural: 'Sales orders', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('customerId', 'Customer', FT.ref, ref: tCustomer, req: true),
    Fld('orderDate', 'Order date', FT.date, req: true),
    Fld('deliveryDate', 'Delivery date', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('status', 'Status', FT.choice, opts: sorderStatus, def: 'Draft'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('customerName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('orderDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'SO',
  dateKey: 'orderDate',
  descending: true,
  alert: (r) => sorderAlert(r),
  beforeSave: sorderBefore,
  actions: [
      RecAction('Confirm', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Draft', (r) => {'status': 'Confirmed'}, roles: {'org_admin', 'mgmt', 'sales'}, ),
      RecAction('Delivered', Icons.local_shipping_rounded, (r) => r.s('status') == 'Confirmed', (r) => {'status': 'Delivered'}, roles: {'org_admin', 'mgmt', 'sales', 'stores'}, ),
      RecAction('Invoiced', Icons.task_alt, (r) => r.s('status') == 'Delivered', (r) => {'status': 'Invoiced'}, roles: {'org_admin', 'mgmt', 'finance'}, ),
      RecAction('Cancel', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Draft' || r.s('status') == 'Confirmed', (r) => {'status': 'Cancelled'}, roles: {'org_admin', 'mgmt', 'sales'}, confirm: 'Cancel this order?', ),
    ],
);

final specPorder = Spec(
  type: tPorder, title: 'Purchase order', plural: 'Purchase orders', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('vendorId', 'Vendor', FT.ref, ref: tVendor, req: true),
    Fld('orderDate', 'Order date', FT.date, req: true),
    Fld('expectedDate', 'Expected date', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('status', 'Status', FT.choice, opts: porderStatus, def: 'Draft'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('vendorName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('orderDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'PO',
  dateKey: 'orderDate',
  descending: true,
  alert: (r) => porderAlert(r),
  actions: [
      RecAction('Approve', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Draft', (r) => {'status': 'Approved'}, roles: {'org_admin', 'mgmt'}, ),
      RecAction('Received', Icons.task_alt, (r) => r.s('status') == 'Approved', (r) => {'status': 'Received'}, roles: {'org_admin', 'mgmt', 'purchase', 'stores'}, ),
      RecAction('Cancel', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Draft' || r.s('status') == 'Approved', (r) => {'status': 'Cancelled'}, roles: {'org_admin', 'mgmt', 'purchase'}, confirm: 'Cancel this order?', ),
    ],
);

final specInvoice = Spec(
  type: tInvoice, title: 'Sales invoice', plural: 'Sales invoices', icon: Icons.build_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('customerId', 'Customer', FT.ref, ref: tCustomer, req: true),
    Fld('invDate', 'Inv date', FT.date, req: true),
    Fld('dueDate', 'Due date', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('taxPct', 'Tax %', FT.number, def: '0'),
    Fld('total', 'Total', FT.money),
    Fld('paid', 'Paid', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('status', 'Status', FT.choice, opts: invoiceStatus, def: 'Unpaid'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('customerName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('invDate')), fmtDate(r.s('dueDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  statusKey: 'status',
  numberPrefix: 'INV',
  dateKey: 'invDate',
  descending: true,
  alert: (r) => invoiceAlert(r),
  beforeSave: invoiceBefore,
  children: [ChildDef(tReceipt, 'invoiceId', 'Receipts')],
);

final specReceipt = Spec(
  type: tReceipt, title: 'Receipt', plural: 'Receipts', icon: Icons.folder_rounded, color: const Color(0xFF6B7A90),
  fields: [
    Fld('invoiceId', 'Sales invoice', FT.ref, ref: tInvoice, req: true),
    Fld('payDate', 'Pay date', FT.date, req: true),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('mode', 'Mode', FT.choice, opts: receiptMode, def: 'Cash'),
    Fld('reference', 'Reference', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('invoiceName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('payDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('mode')]),
  numberPrefix: 'RCT',
  dateKey: 'payDate',
  descending: true,
  beforeSave: receiptBefore,
  afterSave: receiptAfter,
);

final specBill = Spec(
  type: tBill, title: 'Purchase bill', plural: 'Purchase bills', icon: Icons.local_shipping_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('vendorId', 'Vendor', FT.ref, ref: tVendor, req: true),
    Fld('billDate', 'Bill date', FT.date, req: true),
    Fld('dueDate', 'Due date', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('taxPct', 'Tax %', FT.number, def: '0'),
    Fld('total', 'Total', FT.money),
    Fld('paid', 'Paid', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('status', 'Status', FT.choice, opts: billStatus, def: 'Unpaid'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('vendorName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('billDate')), fmtDate(r.s('dueDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  statusKey: 'status',
  numberPrefix: 'PBL',
  dateKey: 'billDate',
  descending: true,
  alert: (r) => billAlert(r),
  beforeSave: billBefore,
  children: [ChildDef(tVpay, 'billId', 'Payments')],
);

final specVpay = Spec(
  type: tVpay, title: 'Vendor payment', plural: 'Vendor payments', icon: Icons.fact_check_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('billId', 'Purchase bill', FT.ref, ref: tBill, req: true),
    Fld('payDate', 'Pay date', FT.date, req: true),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('mode', 'Mode', FT.choice, opts: vpayMode, def: 'Cash'),
    Fld('reference', 'Reference', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('billName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('payDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('mode')]),
  numberPrefix: 'VPY',
  dateKey: 'payDate',
  descending: true,
  beforeSave: vpayBefore,
  afterSave: vpayAfter,
);

final specWorkorder = Spec(
  type: tWorkorder, title: 'Work order', plural: 'Production work orders', icon: Icons.badge_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('product', 'Product', FT.text, req: true),
    Fld('bom', 'Bill of material', FT.multiline),
    Fld('qty', 'Qty', FT.number),
    Fld('startDate', 'Start date', FT.date),
    Fld('dueDate', 'Due date', FT.date),
    Fld('cost', 'Cost', FT.money),
    Fld('status', 'Status', FT.choice, opts: workorderStatus, def: 'Planned'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('product')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('dueDate')), r.s('qty'), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'WO',
  dateKey: 'startDate',
  descending: true,
  alert: (r) => workorderAlert(r),
  actions: [
      RecAction('Start', Icons.play_arrow_rounded, (r) => r.s('status') == 'Planned', (r) => {'status': 'In progress'}, roles: {'org_admin', 'mgmt', 'production'}, ),
      RecAction('Complete', Icons.task_alt, (r) => r.s('status') == 'In progress', (r) => {'status': 'Completed'}, roles: {'org_admin', 'mgmt', 'production'}, ),
      RecAction('Cancel', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Planned' || r.s('status') == 'In progress', (r) => {'status': 'Cancelled'}, roles: {'org_admin', 'mgmt', 'production'}, confirm: 'Cancel this work order?', ),
    ],
);

final specVoucher = Spec(
  type: tVoucher, title: 'Voucher', plural: 'Vouchers and ledgers', icon: Icons.people_alt_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('voucherDate', 'Voucher date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: voucherKind, def: 'Receipt'),
    Fld('account', 'Account', FT.text, req: true),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('narration', 'Narration', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('account')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('voucherDate')), r.s('kind'), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  numberPrefix: 'VCH',
  dateKey: 'voucherDate',
  descending: true,
  beforeSave: voucherBefore,
);

final specEmployee = Spec(
  type: tEmployee, title: 'Employee', plural: 'Employees', icon: Icons.receipt_long_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('designation', 'Designation', FT.text),
    Fld('department', 'Department', FT.text),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('joinDate', 'Join date', FT.date),
    Fld('salary', 'Salary', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('designation'), r.s('department'), (r.s('salary').isEmpty ? '' : money(num_(r, 'salary')))]),
  dateKey: 'joinDate',
  descending: true,
  beforeSave: employeeBefore,
  children: [ChildDef(tLeave, 'employeeId', 'Leave')],
);

final specLeave = Spec(
  type: tLeave, title: 'Leave', plural: 'Leave', icon: Icons.inventory_2_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('employeeId', 'Employee', FT.ref, ref: tEmployee, req: true),
    Fld('fromDate', 'From date', FT.date, req: true),
    Fld('toDate', 'To date', FT.date, req: true),
    Fld('reason', 'Reason', FT.text),
    Fld('status', 'Status', FT.choice, opts: leaveStatus, def: 'Requested'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('employeeName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('fromDate')), fmtDate(r.s('toDate')), r.s('reason')]),
  statusKey: 'status',
  dateKey: 'fromDate',
  descending: true,
  beforeSave: leaveBefore,
  actions: [
      RecAction('Approve', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Requested', (r) => {'status': 'Approved'}, roles: {'org_admin', 'mgmt', 'hr'}, ),
      RecAction('Reject', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Requested', (r) => {'status': 'Rejected'}, roles: {'org_admin', 'mgmt', 'hr'}, ),
    ],
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tCustomer: specCustomer,
  tVendor: specVendor,
  tItem: specItem,
  tMove: specMove,
  tSorder: specSorder,
  tPorder: specPorder,
  tInvoice: specInvoice,
  tReceipt: specReceipt,
  tBill: specBill,
  tVpay: specVpay,
  tWorkorder: specWorkorder,
  tVoucher: specVoucher,
  tEmployee: specEmployee,
  tLeave: specLeave,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tPorder && f.key == 'status' && !Perms.hasAny({'org_admin', 'mgmt'})) return [for (final o in f.opts) if (o != 'Approved') o];
  if (spec.type == tLeave && f.key == 'status' && !Perms.hasAny({'org_admin', 'mgmt', 'hr'})) return [for (final o in f.opts) if (o != 'Approved') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


Future<Map<String, dynamic>?> customerBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tCustomer)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<Map<String, dynamic>?> vendorBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tVendor)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

int itemAlert(Rec r) => num_(r, 'stock') <= 0 ? 3 : (num_(r, 'stock') <= num_(r, 'reorderLevel') ? 2 : (dateAlert(r.s('expiry'), 10)) == 3 ? 3 : ((dateAlert(r.s('expiry'), 10)) == 2 ? 2 : 1));

Future<Map<String, dynamic>?> itemBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tItem)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<Map<String, dynamic>?> moveBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['qty']) <= 0) {
    _say('Quantity must be more than zero.');
    return null;
  }
  final pid = '${d['itemId'] ?? ''}';
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var cur = 0.0;
      for (final c in await Store.list(tMove)) {
        if (c.s('itemId') != pid || c.id == existing?.id) continue;
        cur += _nv(c.data['qty']) * ({'Sale', 'Production out', 'Return out', 'Damage', 'Count loss'}.contains('${c.data['kind'] ?? ''}') ? -1 : 1);
      }
      if (cur + _nv(d['qty']) * ({'Sale', 'Production out', 'Return out', 'Damage', 'Count loss'}.contains('${d['kind'] ?? ''}') ? -1 : 1) < -0.0001) {
        _say('Not enough available: only ${cur.toStringAsFixed(0)} left.');
        return null;
      }
    }
  }
  return d;
}

Future<void> moveAfter(Rec rec) async {
  final pid = rec.s('itemId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tMove)) {
        if (c.s('itemId') != pid) continue;
        sum += _nv(c.data['qty']) * ({'Sale', 'Production out', 'Return out', 'Damage', 'Count loss'}.contains('${c.data['kind'] ?? ''}') ? -1 : 1);
      }
      final nd = <String, dynamic>{...p.data, 'stock': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await itemBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tItem, id: p.id, data: nd2, audit: false);
    }
  }
}

int sorderAlert(Rec r) {
  if ({'Delivered', 'Cancelled'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('deliveryDate'), 5);
}

Future<Map<String, dynamic>?> sorderBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['amount'])) {
    _say('Discount cannot be more than the amount.');
    return null;
  }
  return d;
}

int porderAlert(Rec r) {
  if ({'Approved', 'Received', 'Cancelled'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('expectedDate'), 5);
}

int invoiceAlert(Rec r) {
  if ({'Paid'}.contains(r.s('status'))) return 1;
  if (num_(r, 'balance') <= 0.5) return 1;
  return dateAlert(r.s('dueDate'), 5);
}

Map<String, dynamic> _calcInvoice(Map<String, dynamic> d) {
  d['total'] = double.parse(((_nv(d['amount'])-_nv(d['discount']))*(1+_nv(d['taxPct'])/100)).toStringAsFixed(2));
  d['balance'] = double.parse((_nv(d['total'])-_nv(d['paid'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> invoiceBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['amount'])) {
    _say('Discount cannot be more than the amount.');
    return null;
  }
  _calcInvoice(d);
  d['status'] = _nv(d['balance']) <= 0.5 ? 'Paid' : (_nv(d['paid']) > 0 ? 'Part paid' : 'Unpaid');
  return d;
}

Future<Map<String, dynamic>?> receiptBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

Future<void> receiptAfter(Rec rec) async {
  final pid = rec.s('invoiceId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tReceipt)) {
        if (c.s('invoiceId') != pid) continue;
        sum += _nv(c.data['amount']) * 1;
      }
      final nd = <String, dynamic>{...p.data, 'paid': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await invoiceBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tInvoice, id: p.id, data: nd2, audit: false);
    }
  }
}

int billAlert(Rec r) {
  if ({'Paid'}.contains(r.s('status'))) return 1;
  if (num_(r, 'balance') <= 0.5) return 1;
  return dateAlert(r.s('dueDate'), 5);
}

Map<String, dynamic> _calcBill(Map<String, dynamic> d) {
  d['total'] = double.parse(((_nv(d['amount'])-_nv(d['discount']))*(1+_nv(d['taxPct'])/100)).toStringAsFixed(2));
  d['balance'] = double.parse((_nv(d['total'])-_nv(d['paid'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> billBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['amount'])) {
    _say('Discount cannot be more than the amount.');
    return null;
  }
  _calcBill(d);
  d['status'] = _nv(d['balance']) <= 0.5 ? 'Paid' : (_nv(d['paid']) > 0 ? 'Part paid' : 'Unpaid');
  return d;
}

Future<Map<String, dynamic>?> vpayBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

Future<void> vpayAfter(Rec rec) async {
  final pid = rec.s('billId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tVpay)) {
        if (c.s('billId') != pid) continue;
        sum += _nv(c.data['amount']) * 1;
      }
      final nd = <String, dynamic>{...p.data, 'paid': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await billBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tBill, id: p.id, data: nd2, audit: false);
    }
  }
}

int workorderAlert(Rec r) {
  if ({'Completed', 'Cancelled'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('dueDate'), 3);
}

Future<Map<String, dynamic>?> voucherBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

Future<Map<String, dynamic>?> employeeBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tEmployee)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<Map<String, dynamic>?> leaveBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if ('${d['toDate'] ?? ''}'.compareTo('${d['fromDate'] ?? ''}') < 0) {
    _say('The end date is before the start date.');
    return null;
  }
  return d;
}