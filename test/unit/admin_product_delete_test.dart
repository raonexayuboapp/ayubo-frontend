import 'dart:async';

import 'package:ayubo_customer_app/l10n/app_localizations.dart';
import 'package:ayubo_customer_app/screens/admin_products_screen.dart';
import 'package:ayubo_customer_app/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api implements ApiService {
  int deletes = 0;
  int loads = 0;
  final pending = Completer<String>();

  @override
  Future<Map<String, dynamic>> adminListProducts({
    String search = '',
    String status = '',
    int page = 1,
    String? lang,
  }) async {
    loads++;
    return {
      'products': loads > 1
          ? <Map<String, dynamic>>[]
          : [
              {
                'id': 7,
                'name': 'Bio Tea',
                'slug': 'bio-tea',
                'product_type': 'physical',
                'status': 'draft',
                'variant_count': 1,
                'price_cents': 1000,
              },
            ],
      'meta': {'total': loads > 1 ? 0 : 1},
    };
  }

  @override
  Future<String> adminDeleteProduct(int id) {
    expect(id, 7);
    deletes++;
    return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester tester, _Api api, String language) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AdminProductsScreen(api: api),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.delete_outline));
  await tester.pumpAndSettle();
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

void main() {
  for (final language in ['en', 'de']) {
    final delete = language == 'de' ? 'Löschen' : 'Delete';
    final cancel = language == 'de' ? 'Abbrechen' : 'Cancel';
    testWidgets(
      '$language confirmation identifies product and cancel makes no request',
      (tester) async {
        final api = _Api();
        await _open(tester, api, language);
        expect(
          find.textContaining('Bio Tea', findRichText: true),
          findsWidgets,
        );
        expect(find.textContaining('ID 7'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, cancel));
        await tester.pumpAndSettle();
        expect(api.deletes, 0);
        await _finish(tester);
      },
    );
    for (final outcome in ['deleted', 'archived']) {
      testWidgets(
        '$language $outcome refreshes and prevents duplicate requests',
        (tester) async {
          final api = _Api();
          await _open(tester, api, language);
          await tester.tap(find.widgetWithText(TextButton, delete));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(api.deletes, 1);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.byIcon(Icons.delete_outline), findsNothing);
          api.pending.complete(outcome);
          await tester.pumpAndSettle();
          expect(api.loads, 2);
          expect(find.text('Bio Tea'), findsNothing);
          final l10n = lookupAppLocalizations(Locale(language));
          expect(
            find.text(
              outcome == 'deleted'
                  ? l10n.adminProductDeleted
                  : l10n.adminProductArchivedOnDelete,
            ),
            findsOneWidget,
          );
          await _finish(tester);
        },
      );
    }
    for (final status in [null, 403, 404, 409, 500, 503, 422]) {
      testWidgets(
        '$language failure $status displays message and permits retry',
        (tester) async {
          final api = _Api();
          await _open(tester, api, language);
          await tester.tap(find.widgetWithText(TextButton, delete));
          await tester.pump();
          api.pending.completeError(
            ApiException('Validation detail', statusCode: status),
          );
          await tester.pumpAndSettle();
          expect(api.deletes, 1);
          expect(api.loads, 1);
          expect(find.byIcon(Icons.delete_outline), findsOneWidget);
          expect(find.byType(SnackBar), findsOneWidget);
          final l10n = lookupAppLocalizations(Locale(language));
          final message = switch (status) {
            null => l10n.adminProductDeleteNetworkError,
            403 => l10n.adminProductDeleteForbidden,
            404 => l10n.adminProductDeleteNotFound,
            409 => l10n.adminProductDeleteInUse,
            503 => l10n.adminProductDeleteBusy,
            422 => 'Validation detail',
            _ => l10n.adminProductDeleteFailed,
          };
          expect(find.text(message), findsOneWidget);
          await _finish(tester);
        },
      );
    }
  }
}
