import 'package:ayubo_customer_app/l10n/app_localizations.dart';
import 'package:ayubo_customer_app/screens/gift_vouchers_screen.dart';
import 'package:ayubo_customer_app/services/cart_state.dart';
import 'package:ayubo_customer_app/theme/app_theme.dart';
import 'package:ayubo_customer_app/widgets/app_bottom_bar.dart';
import 'package:ayubo_customer_app/widgets/home/home_promo_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap({
  required Widget child,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
}) {
  return MaterialApp(
    locale: locale,
    themeMode: themeMode,
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('de')],
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    CartState.instance.clear();
  });

  group('AppBottomBar 5-tab navigation', () {
    testWidgets('renders 5 destinations in exact order with cart badge (EN)', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      CartState.instance.count.value = 5;

      await tester.pumpWidget(
        _wrap(
          locale: const Locale('en'),
          child: const Scaffold(
            body: SizedBox.shrink(),
            bottomNavigationBar: AppBottomBar(currentIndex: 3, user: {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.destinations.length, 5);
      expect(navBar.selectedIndex, 3);

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Products'), findsOneWidget);
      expect(find.text('Family'), findsOneWidget);
      expect(find.text('Gift Vouchers'), findsOneWidget);
      expect(find.text('Cart'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'renders German labels cleanly at 360px width without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrap(
            locale: const Locale('de'),
            child: const Scaffold(
              body: SizedBox.shrink(),
              bottomNavigationBar: AppBottomBar(currentIndex: 4, user: {}),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.selectedIndex, 4);

        expect(find.text('Start'), findsOneWidget);
        expect(find.text('Produkte'), findsOneWidget);
        expect(find.text('Familie'), findsOneWidget);
        expect(find.text('Gutscheine'), findsOneWidget);
        expect(find.text('Warenkorb'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('handles non-tab index (-1 on ProfileScreen) without error', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          child: const Scaffold(
            body: SizedBox.shrink(),
            bottomNavigationBar: AppBottomBar(currentIndex: -1, user: {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('HomePromoBanner navigation', () {
    testWidgets('tapping promo banner navigates to GiftVouchersScreen', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          child: const Scaffold(body: HomePromoBanner(user: {})),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(HomePromoBanner));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(GiftVouchersScreen), findsOneWidget);
    });
  });
}
