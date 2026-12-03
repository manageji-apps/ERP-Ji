import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Customers', const Color(0xFF2F6AE0), () => Perms.canRead(tCustomer), () => EntityListScreen(spec: specCustomer)),
      Module(Icons.receipt_long_rounded, 'Vendors', const Color(0xFF2EA66B), () => Perms.canRead(tVendor), () => EntityListScreen(spec: specVendor)),
      Module(Icons.inventory_2_rounded, 'Items and stock', const Color(0xFFF08A24), () => Perms.canRead(tItem), () => EntityListScreen(spec: specItem)),
      Module(Icons.event_note_rounded, 'Stock movements', const Color(0xFF8B6CF0), () => Perms.canRead(tMove), () => EntityListScreen(spec: specMove, prefill: {'moveDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Sales orders', const Color(0xFFE5484D), () => Perms.canRead(tSorder), () => EntityListScreen(spec: specSorder, prefill: {'orderDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Purchase orders', const Color(0xFF0EA5C6), () => Perms.canRead(tPorder), () => EntityListScreen(spec: specPorder, prefill: {'orderDate': dateStr(today())})),
      Module(Icons.build_rounded, 'Sales invoices', const Color(0xFFF0668F), () => Perms.canRead(tInvoice), () => EntityListScreen(spec: specInvoice, prefill: {'invDate': dateStr(today())})),
      Module(Icons.folder_rounded, 'Receipts', const Color(0xFF6B7A90), () => Perms.canRead(tReceipt), () => EntityListScreen(spec: specReceipt, prefill: {'payDate': dateStr(today())})),
      Module(Icons.local_shipping_rounded, 'Purchase bills', const Color(0xFF2F6AE0), () => Perms.canRead(tBill), () => EntityListScreen(spec: specBill, prefill: {'billDate': dateStr(today())})),
      Module(Icons.fact_check_rounded, 'Vendor payments', const Color(0xFF2EA66B), () => Perms.canRead(tVpay), () => EntityListScreen(spec: specVpay, prefill: {'payDate': dateStr(today())})),
      Module(Icons.badge_rounded, 'Production work orders', const Color(0xFFF08A24), () => Perms.canRead(tWorkorder), () => EntityListScreen(spec: specWorkorder)),
      Module(Icons.people_alt_rounded, 'Vouchers and ledgers', const Color(0xFF8B6CF0), () => Perms.canRead(tVoucher), () => EntityListScreen(spec: specVoucher, prefill: {'voucherDate': dateStr(today())})),
      Module(Icons.receipt_long_rounded, 'Employees', const Color(0xFFE5484D), () => Perms.canRead(tEmployee), () => EntityListScreen(spec: specEmployee)),
      Module(Icons.inventory_2_rounded, 'Leave', const Color(0xFF0EA5C6), () => Perms.canRead(tLeave), () => EntityListScreen(spec: specLeave, prefill: {'fromDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tCustomer)) (Icons.people_alt_rounded, 'Add customer', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specCustomer)),
      if (Perms.canWrite(tVendor)) (Icons.receipt_long_rounded, 'Add vendor', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specVendor)),
      if (Perms.canWrite(tItem)) (Icons.inventory_2_rounded, 'Add item', const Color(0xFFF08A24), () => EntityEditScreen(spec: specItem)),
      if (Perms.canWrite(tMove)) (Icons.event_note_rounded, 'Add stock movement', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specMove, prefill: {'moveDate': dateStr(today())})),
      if (Perms.canWrite(tSorder)) (Icons.assignment_rounded, 'Add sales order', const Color(0xFFE5484D), () => EntityEditScreen(spec: specSorder, prefill: {'orderDate': dateStr(today())})),
      if (Perms.canWrite(tPorder)) (Icons.payments_rounded, 'Add purchase order', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specPorder, prefill: {'orderDate': dateStr(today())})),
      if (Perms.canWrite(tInvoice)) (Icons.build_rounded, 'Add sales invoice', const Color(0xFFF0668F), () => EntityEditScreen(spec: specInvoice, prefill: {'invDate': dateStr(today())})),
      if (Perms.canWrite(tReceipt)) (Icons.folder_rounded, 'Add receipt', const Color(0xFF6B7A90), () => EntityEditScreen(spec: specReceipt, prefill: {'payDate': dateStr(today())})),

    ];
