import 'dart:async';

import 'package:ayubo_customer_app/l10n/app_localizations.dart';
import 'package:ayubo_customer_app/screens/addresses_screen.dart';
import 'package:ayubo_customer_app/screens/checkout_screen.dart';
import 'package:ayubo_customer_app/screens/order_placed_screen.dart';
import 'package:ayubo_customer_app/screens/order_detail_screen.dart';
import 'package:ayubo_customer_app/screens/payment_screen.dart';
import 'package:ayubo_customer_app/services/api_service.dart';
import 'package:ayubo_customer_app/services/payment_provider.dart';
import 'package:ayubo_customer_app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _CheckoutApi implements ApiService {
  final orders = <Map<String, dynamic>>[];
  final started = <int>[];
  final previewSources = <String?>[];
  final previewVoucherIds = <List<int>?>[];
  final previewVoucherCodes = <List<String>?>[];
  final walletPages = <int, List<Map<String, dynamic>>>{};
  final walletDetails = <int, Map<String, dynamic>>{};
  final requestedVoucherDetails = <int>[];
  final additionalVouchers = <Map<String, dynamic>>[];
  bool failVoucherLoadOnce = false;
  bool returnDevAction = false;
  bool requiresShipping = false;
  final addresses = <Map<String, dynamic>>[];
  List<String> paymentMethods = ['standard', 'paypal'];
  int? membershipDue;
  Completer<void>? membershipPreview;
  int? voucherDue;
  int amountDue = 895;
  int orderTotal = 895;
  Map<String, dynamic>? savedOrder;

  @override
  Future<Map<String, dynamic>> getCart() async => {
    'can_checkout': true,
    'items': [
      <String, dynamic>{
        'id': 1,
        'name': 'QA item',
        'type': 'service',
        'quantity': 1,
        'unit_price_cents': 895,
        'line_total_cents': 895,
      },
    ],
  };

  @override
  Future<List<Map<String, dynamic>>> listAddresses() async => [...addresses];

  @override
  Future<void> createAddress(Map<String, dynamic> body) async {
    addresses.add({...body, 'id': 7, 'address_type': 'shipping'});
  }

  @override
  Future<void> updateAddress(int id, Map<String, dynamic> body) async {
    addresses.singleWhere((address) => address['id'] == id).addAll(body);
  }

  @override
  Future<void> deleteAddress(int id) async {
    addresses.removeWhere((address) => address['id'] == id);
  }

  @override
  Future<List<Map<String, dynamic>>> usableVouchers() async {
    if (failVoucherLoadOnce) {
      failVoucherLoadOnce = false;
      throw ApiException('Wallet unavailable');
    }
    return [
      if (voucherDue != null)
        {'id': 44, 'suffix': 'QA44', 'balance_cents': 895},
      ...additionalVouchers,
    ];
  }

  @override
  Future<Map<String, dynamic>> listVouchers({int page = 1}) async => {
    'vouchers': walletPages[page] ?? <Map<String, dynamic>>[],
    'meta': {'total_pages': walletPages.length},
  };

  @override
  Future<Map<String, dynamic>> getVoucher(int id) async {
    requestedVoucherDetails.add(id);
    return walletDetails[id]!;
  }

  @override
  Future<Map<String, dynamic>> shippingQuote({
    int? addressId,
    String? country,
  }) async => {
    'requires_shipping': requiresShipping,
    if (requiresShipping) ...{
      'status': addressId == null ? 'needs_address' : 'ok',
      'options': [
        if (addressId != null)
          {'method_id': 3, 'name': 'Delivery', 'price_cents': 0, 'free': true},
      ],
    },
  };

  @override
  Future<Map<String, dynamic>> checkoutPreview({
    int? addressId,
    int? methodId,
    String? paymentSource,
    List<String>? voucherCodes,
    List<int>? voucherIds,
  }) async {
    previewSources.add(paymentSource);
    previewVoucherIds.add(voucherIds);
    previewVoucherCodes.add(voucherCodes);
    if (paymentSource == 'membership_credit') await membershipPreview?.future;
    amountDue = switch (paymentSource) {
      'membership_credit' => membershipDue ?? 895,
      'gift_voucher' => voucherDue ?? 895,
      _ => orderTotal,
    };
    return {
      if (membershipDue != null)
        'membership': {
          'available': true,
          'balance_cents': 895,
          'discount_percent': 10,
          'pricing': {
            'total_cents': 895,
            'credit_cents': 895 - membershipDue!,
            'pay_cents': membershipDue,
          },
        },
      if (voucherIds?.contains(44) == true || voucherCodes?.isNotEmpty == true)
        'voucher': {
          'available': true,
          'pricing': {
            'total_cents': 895,
            'voucher_cents': 895 - voucherDue!,
            'pay_cents': voucherDue,
          },
        },
      'goods_cents': orderTotal,
      'payment_methods': paymentMethods,
      'standalone': <String, dynamic>{
        'total_cents': orderTotal,
        'pay_cents': orderTotal,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> placeOrder(Map<String, dynamic> body) async {
    orders.add(body);
    savedOrder = <String, dynamic>{
      'id': 14,
      'number': 'QA-14',
      'status': 'received',
      'payment_status': amountDue == 0 ? 'paid' : 'unpaid',
      'payment_provider': switch (body['payment_method']) {
        'paypal' => 'paypal',
        'standard' => 'dev',
        _ => null,
      },
      'totals': <String, dynamic>{'total_cents': 895},
    };
    return {'order': savedOrder};
  }

  @override
  Future<Map<String, dynamic>> getOrder(int id) async {
    return savedOrder!;
  }

  @override
  Future<Map<String, dynamic>> payOrder(int id) async {
    started.add(id);
    return {
      'payment': <String, dynamic>{
        'id': 27,
        'amount_cents': amountDue,
        'provider': returnDevAction ? 'dev' : savedOrder?['payment_provider'],
      },
      'action': returnDevAction
          ? <String, dynamic>{'type': 'dev_confirm'}
          : <String, dynamic>{
              'type': 'paypal_approval',
              'approval_url':
                  'https://www.sandbox.paypal.com/checkoutnow?token=QA',
              'capture_path': '/api/payments/27/paypal/capture',
            },
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(
  WidgetTester tester,
  _CheckoutApi api, {
  Locale locale = const Locale('en'),
  Size surfaceSize = const Size(800, 1650),
  double textScale = 1,
  ThemeData? theme,
  Widget? home,
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home ?? CheckoutScreen(user: const {'id': 5}, api: api),
    ),
  );
  await tester.pumpAndSettle();
}

bool? _selected(WidgetTester tester, String label) {
  final choice = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.inMutuallyExclusiveGroup == true,
    ),
  );
  return tester.widget<Semantics>(choice).properties.selected;
}

Future<void> _place(
  WidgetTester tester,
  _CheckoutApi api, {
  String source = 'transaction',
  List<int>? voucherIds,
  List<String>? voucherCodes,
}) async {
  final terms = find.widgetWithText(
    CheckboxListTile,
    'I accept the terms and conditions and the cancellation policy.',
  );
  await tester.scrollUntilVisible(
    terms,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(terms);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Place Order'));
  await tester.pumpAndSettle();

  expect(api.previewSources, isNotEmpty);
  expect(api.previewSources.last, source);
  final body = {...api.orders.single};
  expect(body.remove('checkout_key'), isA<String>());
  expect(body, {
    'expected_total_cents': 895,
    'expected_pay_cents': api.amountDue,
    if (api.amountDue > 0)
      'payment_method': api.savedOrder?['payment_provider'] == 'paypal'
          ? 'paypal'
          : 'standard',
    'accept_terms': true,
    'payment_source': source,
    'pay_with_membership': source == 'membership_credit',
    if (voucherCodes != null) 'voucher_codes': voucherCodes,
    if (voucherIds != null ||
        (source == 'gift_voucher' && voucherCodes == null))
      'voucher_ids': voucherIds ?? [44],
    if (api.requiresShipping) 'shipping_address_id': 7,
    if (api.requiresShipping) 'shipping_method_id': 3,
  });
}

Future<void> _payNow(WidgetTester tester) async {
  final button = find.text('Pay Now');
  await tester.scrollUntilVisible(button, 250);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Opacity _providerOpacity(WidgetTester tester) => tester.widget<Opacity>(
  find.ancestor(of: find.text('PayPal'), matching: find.byType(Opacity)).first,
);

Future<void> _fillShippingAddress(WidgetTester tester) async {
  for (final entry in {
    'Recipient Name': 'Jane Doe',
    'Street and House Number': 'Testweg 7',
    'Postal Code': '10115',
    'City': 'Berlin',
  }.entries) {
    final field = find.widgetWithText(TextFormField, entry.key);
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
  }
  await _saveShippingAddress(tester);
}

Future<void> _saveShippingAddress(WidgetTester tester) async {
  final save = find.text('Save Address');
  await tester.ensureVisible(save);
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('profile address management adds, edits and deletes shipping', (
    tester,
  ) async {
    final api = _CheckoutApi();
    await _open(tester, api, home: AddressesScreen(api: api));
    await tester.tap(find.text('Add shipping address'));
    await tester.pumpAndSettle();
    await _fillShippingAddress(tester);
    expect(find.textContaining('Testweg 7'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit shipping address'));
    await tester.pumpAndSettle();
    final street = find.widgetWithText(
      TextFormField,
      'Street and House Number',
    );
    await tester.enterText(street, 'Testweg 9');
    await _saveShippingAddress(tester);
    expect(find.textContaining('Testweg 9'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(api.addresses, isEmpty);
  });

  testWidgets('checkout uses a saved shipping address', (tester) async {
    final api = _CheckoutApi()..requiresShipping = true;
    await api.createAddress({
      'recipient': 'Jane Doe',
      'street': 'Testweg 7',
      'postal_code': '10115',
      'city': 'Berlin',
      'country_code': 'DE',
      'is_default': true,
    });

    await _open(tester, api);
    expect(find.text('Jane Doe'), findsOneWidget);
    await _place(tester, api);
  });

  testWidgets('checkout adds and selects a shipping address', (tester) async {
    final api = _CheckoutApi()..requiresShipping = true;
    await _open(tester, api);
    await tester.tap(find.text('Add delivery address').last);
    await tester.pumpAndSettle();

    await _fillShippingAddress(tester);

    expect(api.addresses.single['street'], 'Testweg 7');
    expect(find.text('Jane Doe'), findsOneWidget);
    await _place(tester, api);
  });

  testWidgets('checkout shows both providers and defaults to standard', (
    tester,
  ) async {
    final api = _CheckoutApi();
    await _open(tester, api);
    expect(find.text('Additional Payment Method'), findsOneWidget);
    expect(_selected(tester, 'Pay Normally'), isTrue);
    expect(_selected(tester, 'PayPal'), isFalse);
    await _place(tester, api);
    final placed = tester.widget<OrderPlacedScreen>(
      find.byType(OrderPlacedScreen),
    );
    expect(placed.paymentProvider, PaymentProvider.standard);
    expect(find.byType(PaymentScreen), findsNothing);
    expect(api.started, isEmpty);
    await _payNow(tester);
    expect(find.byType(OrderDetailScreen), findsOneWidget);
    expect(find.byType(PaymentScreen), findsNothing);
  });

  testWidgets(
    'selected PayPal is carried to payment without changing checkout',
    (tester) async {
      final api = _CheckoutApi();
      await _open(tester, api);
      await tester.tap(find.text('PayPal'));
      await tester.pumpAndSettle();
      expect(_selected(tester, 'Pay Normally'), isFalse);
      expect(_selected(tester, 'PayPal'), isTrue);
      await _place(tester, api);
      expect(find.byType(OrderPlacedScreen), findsOneWidget);
      expect(api.started, isEmpty);
      await _payNow(tester);
      final payment = tester.widget<PaymentScreen>(find.byType(PaymentScreen));
      expect(payment.paymentProvider, PaymentProvider.paypal);
      expect(payment.order['id'], 14);
      expect(api.started, [14]);
      expect(find.text('Open PayPal'), findsOneWidget);
      expect(find.text('Payment Successful!'), findsNothing);

      Navigator.of(tester.element(find.byType(PaymentScreen))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('View order'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderDetailScreen), findsOneWidget);
      await _payNow(tester);
      expect(api.started, [14, 14]);
      expect(find.text('Open PayPal'), findsOneWidget);
    },
  );

  testWidgets('a zero order total blocks checkout before payment', (
    tester,
  ) async {
    final api = _CheckoutApi()..orderTotal = 0;
    await _open(tester, api);
    expect(
      find.text('The order total must be greater than zero.'),
      findsOneWidget,
    );
    final place = find.widgetWithText(FilledButton, 'Place Order');
    expect(tester.widget<FilledButton>(place).onPressed, isNull);
    expect(api.orders, isEmpty);
  });

  testWidgets('Pay Normally is disabled when only PayPal is configured', (
    tester,
  ) async {
    final api = _CheckoutApi()..paymentMethods = ['paypal'];
    await _open(tester, api);
    final normal = find
        .ancestor(of: find.text('Pay Normally'), matching: find.byType(InkWell))
        .first;
    expect(tester.widget<InkWell>(normal).onTap, isNull);
    await tester.tap(find.text('PayPal'));
    await tester.pumpAndSettle();
    await _place(tester, api);
    expect(api.orders.single['payment_method'], 'paypal');
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'checkout uses the Family canvas and wide footer in $brightness',
      (tester) async {
        final isDark = brightness == Brightness.dark;
        await _open(
          tester,
          _CheckoutApi(),
          theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
        );

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        final familyCanvas = isDark
            ? const Color(0xFF101812)
            : const Color(0xFFF7F4EC);
        expect(scaffold.backgroundColor, familyCanvas);
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
          familyCanvas,
        );

        final footer = find.byWidget(scaffold.bottomNavigationBar!);
        final payable = find.descendant(
          of: footer,
          matching: find.text('€8.95'),
        );
        final action = find.descendant(
          of: footer,
          matching: find.text('Place Order'),
        );
        expect(
          tester.getCenter(payable).dx,
          lessThan(tester.getCenter(action).dx),
        );
        expect(
          tester.getCenter(payable).dy,
          closeTo(tester.getCenter(action).dy, 1),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'German checkout remains usable at narrow width and larger text',
    (tester) async {
      final api = _CheckoutApi();
      await _open(
        tester,
        api,
        locale: const Locale('de'),
        surfaceSize: const Size(320, 640),
        textScale: 1.4,
      );

      final paypal = find.text('PayPal');
      await tester.scrollUntilVisible(
        paypal,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(paypal);
      await tester.pumpAndSettle();
      await tester.tap(paypal.hitTestable());
      await tester.pumpAndSettle();
      expect(_selected(tester, 'PayPal'), isTrue);

      final terms = find.byType(CheckboxListTile);
      await tester.scrollUntilVisible(
        terms,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(terms);
      await tester.pumpAndSettle();
      await tester.tap(terms.hitTestable());
      await tester.pumpAndSettle();

      final placeOrder = find.widgetWithText(
        FilledButton,
        'Zahlungspflichtig bestellen',
      );
      expect(placeOrder.hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(placeOrder).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('localized provider selector supports switching back', (
    tester,
  ) async {
    await _open(tester, _CheckoutApi(), locale: const Locale('de'));
    expect(find.text('Zusätzliche Zahlungsmethode'), findsOneWidget);
    await tester.tap(find.text('PayPal'));
    await tester.pumpAndSettle();
    expect(_selected(tester, 'PayPal'), isTrue);
    await tester.tap(find.text('Regulär bezahlen'));
    await tester.pumpAndSettle();
    expect(_selected(tester, 'Regulär bezahlen'), isTrue);
  });

  testWidgets(
    'membership fully covers the order and disables external payment',
    (tester) async {
      final api = _CheckoutApi()..membershipDue = 0;
      await _open(tester, api);
      expect(find.text('Membership and Voucher Payment'), findsOneWidget);
      expect(find.text('Pay with Vouchers'), findsOneWidget);
      await tester.tap(find.text('PayPal'));
      await tester.pumpAndSettle();
      final membership = find.textContaining('Pay with Membership');
      await tester.tap(membership);
      await tester.pumpAndSettle();
      expect(_providerOpacity(tester).opacity, lessThan(1));
      await tester.tap(find.text('Pay Normally'));
      await tester.pumpAndSettle();
      expect(_selected(tester, 'PayPal'), isTrue);
      await tester.tap(membership);
      await tester.pumpAndSettle();
      expect(_providerOpacity(tester).opacity, 1);
      await tester.tap(membership);
      await tester.pumpAndSettle();
      await _place(tester, api, source: 'membership_credit');
      expect(find.text('Pay Now'), findsNothing);
      expect(api.started, isEmpty);
    },
  );

  testWidgets(
    'a purchased bearer voucher is selectable directly from checkout',
    (tester) async {
      const purchased = <String, dynamic>{
        'id': 45,
        'kind': 'gift_voucher',
        'state': 'active',
        'currency': 'EUR',
        'suffix': 'NPQR',
        'balance_cents': 895,
      };
      final claimedByAnotherCustomer = {
        ...purchased,
        'id': 46,
        'suffix': 'QA46',
      };
      final api = _CheckoutApi()
        ..voucherDue = 0
        ..walletPages[1] = [claimedByAnotherCustomer]
        ..walletPages[2] = [purchased]
        ..walletDetails[45] = {...purchased, 'code': 'ABCD-EFGH-JKLM-NPQR'}
        ..walletDetails[46] = {...claimedByAnotherCustomer, 'code': null};
      await _open(tester, api);

      final voucher = find.widgetWithText(
        CheckboxListTile,
        'Voucher •••• NPQR',
      );
      expect(voucher, findsOneWidget);
      expect(find.text('Voucher •••• QA46'), findsNothing);
      expect(api.requestedVoucherDetails, [46, 45]);

      await tester.tap(voucher);
      await tester.pumpAndSettle();
      expect(api.previewVoucherIds.last, isNull);
      expect(api.previewVoucherCodes.last, ['ABCDEFGHJKLMNPQR']);
      await _place(
        tester,
        api,
        source: 'gift_voucher',
        voucherCodes: ['ABCDEFGHJKLMNPQR'],
      );
    },
  );

  testWidgets(
    'lists all available vouchers and previews exactly the selected IDs',
    (tester) async {
      final api = _CheckoutApi()
        ..membershipDue = 300
        ..voucherDue = 500
        ..additionalVouchers.add({
          'id': 45,
          'suffix': 'QA45',
          'balance_cents': 300,
          'expires_at': '2027-12-31',
        });
      await _open(tester, api);
      final first = find.widgetWithText(CheckboxListTile, 'Voucher •••• QA44');
      final second = find.widgetWithText(CheckboxListTile, 'Voucher •••• QA45');
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(find.textContaining('2027-12-31'), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(first).value, isFalse);
      expect(tester.widget<CheckboxListTile>(second).value, isFalse);

      await tester.tap(find.textContaining('Pay with Membership'));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);

      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(api.previewSources.last, 'gift_voucher');
      expect(api.previewVoucherIds.last, [44]);

      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(second).value, isTrue);
      expect(api.previewVoucherIds.last, [44, 45]);

      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(second).value, isFalse);
      expect(api.previewVoucherIds.last, [44]);
    },
  );

  testWidgets(
    'a voucher list failure offers retry and keeps code entry available',
    (tester) async {
      final api = _CheckoutApi()
        ..voucherDue = 500
        ..failVoucherLoadOnce = true;
      await _open(tester, api);
      expect(find.text('Could not load your vouchers.'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Voucher code'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load your vouchers.'), findsNothing);
      expect(
        find.widgetWithText(CheckboxListTile, 'Voucher •••• QA44'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'voucher preview controls provider availability for the remainder',
    (tester) async {
      final api = _CheckoutApi()..voucherDue = 0;
      await _open(tester, api);
      final voucher = find.widgetWithText(
        CheckboxListTile,
        'Voucher •••• QA44',
      );
      await tester.tap(voucher);
      await tester.pumpAndSettle();
      expect(_providerOpacity(tester).opacity, lessThan(1));
      api.voucherDue = 300;
      await tester.tap(voucher);
      await tester.pumpAndSettle();
      expect(_providerOpacity(tester).opacity, 1);
      await tester.tap(voucher);
      await tester.pumpAndSettle();
      expect(_providerOpacity(tester).opacity, 1);
      await tester.tap(find.text('PayPal'));
      await tester.pumpAndSettle();
      await _place(tester, api, source: 'gift_voucher');
      await _payNow(tester);
      expect(
        tester
            .widget<PaymentScreen>(find.byType(PaymentScreen))
            .paymentProvider,
        PaymentProvider.paypal,
      );
      expect(find.text('€3.00'), findsOneWidget);
    },
  );

  testWidgets('a fully covered voucher order skips external payment', (
    tester,
  ) async {
    final api = _CheckoutApi()..voucherDue = 0;
    await _open(tester, api);
    await tester.tap(find.text('PayPal'));
    await tester.tap(
      find.widgetWithText(CheckboxListTile, 'Voucher •••• QA44'),
    );
    await tester.pumpAndSettle();
    await _place(tester, api, source: 'gift_voucher');
    expect(find.text('Pay Now'), findsNothing);
    expect(api.started, isEmpty);
  });

  testWidgets(
    'a stale preview cannot enable a provider while credit is repriced',
    (tester) async {
      final pending = Completer<void>();
      final api = _CheckoutApi()
        ..membershipDue = 300
        ..membershipPreview = pending;
      await _open(tester, api);
      await tester.tap(find.textContaining('Pay with Membership'));
      await tester.pump();
      final choice = find
          .ancestor(of: find.text('PayPal'), matching: find.byType(InkWell))
          .first;
      expect(tester.widget<InkWell>(choice).onTap, isNull);
      expect(_providerOpacity(tester).opacity, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<InkWell>(choice).onTap, isNotNull);
      expect(_providerOpacity(tester).opacity, 1);
    },
  );

  testWidgets('PayPal selection never offers DevGateway confirmation', (
    tester,
  ) async {
    final api = _CheckoutApi()..returnDevAction = true;
    await _open(tester, api);
    await tester.tap(find.text('PayPal'));
    await tester.pumpAndSettle();
    await _place(tester, api);
    await _payNow(tester);
    expect(find.textContaining('PayPal is unavailable'), findsOneWidget);
    expect(find.text('Simulate a failed payment'), findsNothing);
    expect(find.text('Payment Successful!'), findsNothing);
  });
}
