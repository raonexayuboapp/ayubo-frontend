import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../widgets/app_header.dart';
import 'admin_categories_screen.dart';
import 'admin_membership_plans_screen.dart';
import 'admin_products_screen.dart';
import 'admin_shipping_screen.dart';
import 'admin_tax_rates_screen.dart';
import 'admin_users_screen.dart';
import 'admin_vouchers_screen.dart';
import 'admin_orders_screen.dart';
import 'admin_notifications_screen.dart';

class AdminMenuScreen extends StatelessWidget {
  final int currentUserId;
  const AdminMenuScreen({super.key, required this.currentUserId});

  Widget _entry(
    BuildContext context,
    IconData icon,
    String title,
    Widget screen,
  ) {
    final theme = Theme.of(context);
    final goldColor = theme.colorScheme.secondary;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: goldColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: goldColor, size: 20),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        size: 20,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
      ),
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => screen)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppHeader(
        title: l10n?.adminConsole ?? 'Admin Console',
        subtitle: l10n?.adminStoreOps ?? 'Store Operations & Catalog',
        showBackButton: true,
        showAdmin: false,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _entry(
            context,
            Icons.notifications_outlined,
            l10n?.adminNotificationTitle ?? 'Notifications',
            const AdminNotificationsScreen(),
          ),
          _entry(
            context,
            Icons.people_outline,
            l10n?.adminUsers ?? 'Users',
            AdminUsersScreen(currentUserId: currentUserId),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.inventory_2_outlined,
            l10n?.adminProducts ?? 'Products',
            const AdminProductsScreen(),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.category_outlined,
            l10n?.adminCategories ?? 'Categories',
            const AdminCategoriesScreen(),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.percent,
            l10n?.adminTaxRates ?? 'Tax rates',
            const AdminTaxRatesScreen(),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.card_membership_outlined,
            l10n?.adminMembershipPlans ?? 'Membership plans',
            const AdminMembershipPlansScreen(),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.local_shipping_outlined,
            l10n?.adminShipping ?? 'Shipping',
            const AdminShippingScreen(),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.card_giftcard_outlined,
            l10n?.adminVouchers ?? 'Vouchers',
            const AdminVouchersScreen(),
          ),
          Divider(
            height: 1,
            indent: 60,
            endIndent: 20,
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
          _entry(
            context,
            Icons.receipt_long_outlined,
            l10n?.adminOrders ?? 'Orders',
            const AdminOrdersScreen(),
          ),
        ],
      ),
    );
  }
}
