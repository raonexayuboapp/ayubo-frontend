import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_localizations.dart';
import 'theme/app_theme.dart';
import 'providers/app_settings_provider.dart';
import 'screens/auth_gate.dart';
import 'services/snackbar_service.dart';
import 'services/push_notifications.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Ayubo Organics',
      navigatorKey: PushNotifications.instance.navigatorKey,
      scaffoldMessengerKey: SnackbarService.messengerKey,
      navigatorObservers: [SnackbarNavigatorObserver(), PushNotifications.instance.routes],

      // App themes
      themeMode: themeMode,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,

      // English and German localization
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('de')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      // Desktop, mouse, trackpad, and touch scrolling
      scrollBehavior: AppScrollBehavior(),

      // Authenticated session restoration or guest entrance via AuthGate
      home: const AuthGate(),
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}
