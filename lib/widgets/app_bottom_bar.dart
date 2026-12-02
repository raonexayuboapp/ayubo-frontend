import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../screens/cart_screen.dart';
import '../screens/family_screen.dart';
import '../screens/gift_vouchers_screen.dart';
import '../screens/products_screen.dart';
import '../services/cart_state.dart';
import '../services/snackbar_service.dart';
import '../theme/app_theme.dart';

/// Unified customer navigation bar:
/// Home (0), Shop (1), Family (2), Gift Vouchers (3), Cart (4).
///
/// Cart is at index 4 with live count badge synchronization.
class AppBottomBar extends StatelessWidget {
  final int currentIndex;
  final Map<String, dynamic> user;

  const AppBottomBar({
    super.key,
    required this.currentIndex,
    required this.user,
  });

  /// Opens a tab from anywhere in the application.
  /// Clears existing snackbars before navigating.
  /// The navigation stack becomes [Home, tab], ensuring Back always returns to Home.
  static Future<void> open(
    BuildContext context,
    int index,
    Map<String, dynamic> user,
  ) async {
    if (!context.mounted) return;

    // Remove the currently visible snackbar and clear queued snackbars
    // before changing screens.
    SnackbarService.dismissAll(context: context);

    final Widget? screen = switch (index) {
      1 => ProductsScreen(user: user),
      2 => FamilyScreen(user: user),
      3 => GiftVouchersScreen(user: user),
      4 => CartScreen(user: user),
      _ => null, // 0 = Home, which is the first route
    };

    if (!context.mounted) return;

    final nav = Navigator.of(context);
    nav.popUntil((route) => route.isFirst);

    if (screen != null) {
      nav.push(MaterialPageRoute(builder: (_) => screen));
    }
  }

  Widget _cartIcon(int count, {required bool selected}) {
    final icon = Icon(
      selected ? Icons.shopping_bag_rounded : Icons.shopping_bag_outlined,
      size: 22,
    );
    if (count <= 0) return icon;

    return Badge(
      backgroundColor: AppTheme.brandGold,
      textColor: const Color(0xFF1B4332),
      textStyle: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 10,
        height: 1,
      ),
      label: Text(count > 99 ? '99+' : '$count'),
      child: icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final l10n = AppLocalizations.of(context);
    final hasSelection = currentIndex >= 0 && currentIndex <= 4;

    return ValueListenableBuilder<int>(
      valueListenable: CartState.instance.count,
      builder: (context, count, _) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppTheme.emeraldDark, AppTheme.bgDark],
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: AppTheme.brandGold.withValues(alpha: isDark ? 0.30 : 0.22),
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.bgDark.withValues(alpha: isDark ? 0.32 : 0.2),
              blurRadius: 18,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(top: 3),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              height: 68,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              indicatorColor: hasSelection
                  ? AppTheme.brandGold.withValues(alpha: 0.17)
                  : Colors.transparent,
              indicatorShape: const StadiumBorder(),
              labelTextStyle: WidgetStateProperty.resolveWith((states) {
                final selected =
                    hasSelection && states.contains(WidgetState.selected);
                return TextStyle(
                  color: selected ? AppTheme.brandGold : Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 11,
                  height: 1.15,
                );
              }),
              iconTheme: WidgetStateProperty.resolveWith((states) {
                final selected =
                    hasSelection && states.contains(WidgetState.selected);
                return IconThemeData(
                  color: selected ? AppTheme.brandGold : Colors.white,
                  size: 23,
                );
              }),
            ),
            child: NavigationBar(
              selectedIndex: hasSelection ? currentIndex : 0,
              elevation: 0,
              onDestinationSelected: (i) {
                if (!hasSelection || i != currentIndex) {
                  open(context, i, user);
                }
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: hasSelection
                      ? const Icon(Icons.home_rounded)
                      : const Icon(Icons.home_outlined),
                  label: l10n?.navHome ?? 'Home',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.storefront_outlined),
                  selectedIcon: const Icon(Icons.storefront_rounded),
                  label: l10n?.navProducts ?? 'Shop',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.card_membership_outlined),
                  selectedIcon: const Icon(Icons.card_membership_rounded),
                  label: l10n?.navFamily ?? 'Family',
                ),
                NavigationDestination(
                  icon: const Icon(Icons.card_giftcard_outlined),
                  selectedIcon: const Icon(Icons.card_giftcard_rounded),
                  label: l10n?.navGiftVouchers ?? 'Gift Vouchers',
                ),
                NavigationDestination(
                  icon: _cartIcon(count, selected: false),
                  selectedIcon: _cartIcon(count, selected: currentIndex == 4),
                  label: l10n?.navCart ?? 'Cart',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
