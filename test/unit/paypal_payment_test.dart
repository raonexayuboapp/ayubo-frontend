import 'dart:async';

import 'package:ayubo_customer_app/l10n/app_localizations.dart';
import 'package:ayubo_customer_app/screens/payment_screen.dart';
import 'package:ayubo_customer_app/services/api_service.dart';
import 'package:ayubo_customer_app/services/paypal_payment.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _order = <String, dynamic>{
  'id': 14,
  'number': 'QA-14',
  'payment_status': 'unpaid',
  'totals': {'total_cents': 895},
};
final _paid = <String, dynamic>{..._order, 'payment_status': 'paid'};

PaymentRecord _paypal({Object? url, String? status, String? path}) => {
  'payment': {'id': 27, 'amount_cents': 895},
  'action': {
    'type': 'paypal_approval',
    'approval_url': url,
    'provider_status': status,
    'capture_path': path ?? '/api/payments/27/paypal/capture',
  },
};

class _PaymentApi implements ApiService {
  _PaymentApi(this.startResponse);

  final PaymentRecord startResponse;
  final calls = <String>[];
  PaymentRecord order = _order;
  Future<void> Function()? capture;
  bool processing = false;

  @override
  Future<PaymentRecord> payOrder(int id) async {
    calls.add('start:$id');
    if (processing) {
      throw ApiException(
        'A payment is already being processed.',
        statusCode: 409,
      );
    }
    return startResponse;
  }

  @override
  Future<PaymentRecord> getOrder(int id) async {
    calls.add('refresh:$id');
    return order;
  }

  @override
  Future<void> capturePayPal(int id) async {
    calls.add('capture:$id');
    await capture?.call();
  }

  @override
  Future<PaymentRecord> devPayment(String path) async {
    calls.add(path);
    return _paid;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(
  WidgetTester tester,
  _PaymentApi api, {
  PaymentRecord? initialPayment,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PaymentScreen(
        order: _order,
        user: const {'id': 5},
        initialPayment: initialPayment,
        api: api,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('restricts approval to exact HTTPS PayPal hosts', () {
    for (final url in [
      null,
      '',
      'https://',
      'http://www.paypal.com/checkoutnow',
      'https://www.paypal.com.evil.invalid/checkoutnow',
      'https://evil.invalid@www.paypal.com/checkoutnow',
      'https://www.paypal.com:8443/checkoutnow',
      'https://www.paypal.com/invalid path',
    ]) {
      expect(PayPalPayment.approvalUri(url), isNull, reason: '$url');
    }
    expect(
      PayPalPayment.approvalUri('https://www.paypal.com/checkoutnow?token=QA'),
      isNotNull,
    );
    final sandbox = _paypal(url: 'https://www.sandbox.paypal.com/checkoutnow');
    expect(PayPalPayment.fromResponse(sandbox)?.id, 27);
    expect(
      PayPalPayment.fromResponse(
        _paypal(path: '/api/payments/28/paypal/capture'),
      ),
      isNull,
    );
    expect(
      PayPalPayment.fromResponse({
        'action': {'type': 'dev_confirm'},
      }),
      isNull,
    );
  });

  testWidgets('keeps DevGateway simulation and already-paid handling', (
    tester,
  ) async {
    final api = _PaymentApi({
      'payment': {'amount_cents': 895},
      'action': {
        'type': 'dev_confirm',
        'confirm_path': '/api/dev/payments/27/confirm',
        'fail_path': '/api/dev/payments/27/fail',
      },
    });
    await _open(tester, api);
    expect(find.text('Open PayPal'), findsNothing);
    await tester.ensureVisible(find.text('Simulate a failed payment'));
    await tester.tap(find.text('Simulate a failed payment'));
    await tester.pumpAndSettle();
    expect(api.calls, ['start:14', '/api/dev/payments/27/fail', 'start:14']);
    await tester.tap(find.text('Pay €8.95'));
    await tester.pumpAndSettle();
    expect(api.calls.last, '/api/dev/payments/27/confirm');
    expect(find.text('Payment Successful!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    final immediate = _PaymentApi({
      'action': {'type': 'paid'},
      'order': _paid,
    });
    await _open(tester, immediate);
    expect(immediate.calls, ['start:14']);
    expect(find.text('Payment Successful!'), findsOneWidget);
  });

  testWidgets('shows approval without restarting or capturing the order', (
    tester,
  ) async {
    final api = _PaymentApi({});
    await _open(
      tester,
      api,
      initialPayment: _paypal(
        url: 'https://www.sandbox.paypal.com/checkoutnow?token=QA',
      ),
    );
    expect(find.text('Open PayPal'), findsOneWidget);
    final confirm = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Confirm PayPal payment'),
    );
    expect(confirm.onPressed, isNull);
    expect(find.text('Payment Successful!'), findsNothing);
    expect(api.calls, isEmpty);

    const browser = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(browser, (call) async {
      expect(call.method, 'launch');
      expect(
        call.arguments['url'],
        'https://www.sandbox.paypal.com/checkoutnow?token=QA',
      );
      expect(call.arguments['useWebView'], isFalse);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(browser, null));
    await tester.tap(find.text('Open PayPal'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.text('Payment Successful!'), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Confirm PayPal payment'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('rejects a missing or invalid approval link before approval', (
    tester,
  ) async {
    final api = _PaymentApi(_paypal(url: 'https://example.invalid/approve'));
    await _open(tester, api);
    expect(find.textContaining('valid approval link'), findsOneWidget);
    expect(find.text('Open PayPal'), findsNothing);
    expect(find.text('Confirm PayPal payment'), findsNothing);
    expect(api.calls, ['start:14']);
  });

  testWidgets('captures once and waits for refreshed paid order', (
    tester,
  ) async {
    final pending = Completer<void>();
    final api = _PaymentApi(_paypal(status: 'APPROVED'))
      ..capture = (() => pending.future)
      ..order = _paid;
    await _open(tester, api);
    final confirm = find.widgetWithText(
      OutlinedButton,
      'Confirm PayPal payment',
    );
    final onPressed = tester.widget<OutlinedButton>(confirm).onPressed!;
    onPressed();
    onPressed();
    await tester.pump();
    expect(api.calls, ['start:14', 'capture:27']);
    expect(find.text('Payment Successful!'), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(api.calls, ['start:14', 'capture:27', 'refresh:14']);
    expect(find.text('Payment Successful!'), findsOneWidget);
  });

  testWidgets('keeps unpaid, cancelled and failed capture results resumable', (
    tester,
  ) async {
    final api = _PaymentApi(_paypal(status: 'APPROVED'));
    await _open(tester, api);
    final confirm = find.widgetWithText(
      OutlinedButton,
      'Confirm PayPal payment',
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.textContaining('not confirmed yet'), findsOneWidget);

    api
      ..capture = (() async => throw ApiException('Approval not completed'))
      ..order = {..._order, 'status': 'cancelled'};
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(api.calls, [
      'start:14',
      'capture:27',
      'refresh:14',
      'capture:27',
      'refresh:14',
    ]);
    expect(find.text('Payment Successful!'), findsNothing);
    expect(tester.widget<OutlinedButton>(confirm).onPressed, isNotNull);
  });

  testWidgets('recovers a processing capture after screen recreation', (
    tester,
  ) async {
    final api = _PaymentApi(_paypal(status: 'APPROVED'));
    await _open(tester, api);
    await tester.tap(find.text('Confirm PayPal payment'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    api
      ..processing = true
      ..order = _paid;
    await _open(tester, api);
    await tester.tap(find.text('Confirm PayPal payment'));
    await tester.pumpAndSettle();
    expect(api.calls, [
      'start:14',
      'capture:27',
      'refresh:14',
      'start:14',
      'capture:27',
      'refresh:14',
    ]);
    expect(find.text('Payment Successful!'), findsOneWidget);
  });
}
