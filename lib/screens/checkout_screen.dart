import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/cart_state.dart';
import '../services/payment_provider.dart';
import '../utils/address_text.dart';
import '../utils/countries.dart';
import '../utils/money.dart';
import '../utils/request_key.dart';
import '../widgets/app_header.dart';
import '../widgets/product_image.dart';
import 'address_form_screen.dart';
import 'order_placed_screen.dart';

/// German law (§ 312j Abs. 3 BGB) requires this button to say that the order obliges the customer to pay.
String _placeOrderText(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');

  return isDe
      ? 'Zahlungspflichtig bestellen'
      : (l10n?.placeOrder ?? 'Place order');
}

class CheckoutScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  final ApiService? api;
  const CheckoutScreen({super.key, required this.user, this.api});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final String _checkoutKey = newRequestKey(32);

  Map<String, dynamic>? _cart;
  List<Map<String, dynamic>> _addresses = [];
  Map<String, dynamic>? _quote;
  Map<String, dynamic>? _preview;

  int? _shippingAddressId;
  int? _methodId;

  PaymentProvider _paymentProvider = PaymentProvider.standard;
  ApiService get _api => widget.api ?? ApiService.instance;

  bool _useMembership = false;
  bool _accepted = false;

  final _voucherInput = TextEditingController();
  final List<Map<String, dynamic>> _vouchers = [];

  List<Map<String, dynamic>> _owned = [];
  final Set<int> _pickedOwned = {};

  bool _checkingVoucher = false;
  String? _voucherError;

  bool _loading = true;
  bool _refreshing = false;
  bool _placing = false;

  String? _loadError;
  String? _formError;

  Map<String, String> _serverErrors = {};

  int _loadRequest = 0;
  int _refreshRequest = 0;
  int? _confirmedPreviewRequest;
  bool _quoteNeedsRefresh = false;

  // ---------- derived values ----------

  String get _fullName =>
      '${widget.user['first_name'] ?? ''} ${widget.user['last_name'] ?? ''}'
          .trim();

  List<Map<String, dynamic>> get _items =>
      ((_cart?['items'] as List<dynamic>?) ?? const [])
          .cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get _options =>
      ((_quote?['options'] as List<dynamic>?) ?? const [])
          .cast<Map<String, dynamic>>();

  String? get _quoteStatus => _quote?['status'] as String?;

  bool get _requiresShipping => _quote?['requires_shipping'] == true;

  Map<String, dynamic>? get _membership =>
      _preview?['membership'] as Map<String, dynamic>?;

  Map<String, dynamic>? get _chosen {
    final p = _preview;
    if (p == null) return null;

    if (_useMembership) {
      return _membership?['pricing'] as Map<String, dynamic>?;
    }

    if (_hasVouchers) {
      return (_preview?['voucher'] as Map<String, dynamic>?)?['pricing']
          as Map<String, dynamic>?;
    }

    return p['standalone'] as Map<String, dynamic>?;
  }

  int _cents(String key) => (_chosen?[key] as num?)?.toInt() ?? 0;

  int _valueCents(dynamic value) => (value as num?)?.toInt() ?? 0;

  int get _total =>
      _chosen != null ? _cents('total_cents') : (_goods + _shipping);

  int get _discount => _cents('discount_cents');

  int get _credit => _cents('credit_cents');

  bool get _vouchersAllowed =>
      _items.every((i) => i['type'] == 'physical' || i['type'] == 'service');

  bool get _hasVouchers => _vouchers.isNotEmpty || _pickedOwned.isNotEmpty;
  int get _voucherApplied => _hasVouchers ? _cents('voucher_cents') : 0;
  int get _toPay => _cents('pay_cents');

  bool get _previewIsCurrent => _confirmedPreviewRequest == _refreshRequest;
  bool _methodAvailable(PaymentProvider method) =>
      (_preview?['payment_methods'] as List<dynamic>?)?.contains(method.name) ==
      true;

  bool get _noBalance => _previewIsCurrent && _chosen?['pay_cents'] == 0;

  bool get _fullyCovered => _noBalance && _total > 0;

  int get _goods => (_preview?['goods_cents'] as num?)?.toInt() ?? 0;

  int get _shipping => (_preview?['shipping_cents'] as num?)?.toInt() ?? 0;

  int get _productDiscount => _valueCents(_cart?['product_discount_cents']);

  int get _originalGoods => _goods + _productDiscount;

  bool _itemHasProductDiscount(Map<String, dynamic> item) {
    if (item['has_product_discount'] == true) return true;

    final type = item['discount_type'] as String?;
    if (type == 'percentage' || type == 'fixed') return true;

    return _valueCents(item['unit_discount_cents']) > 0;
  }

  bool get _hasProductDiscountedItems => _items.any(_itemHasProductDiscount);

  String? get _blocker {
    final cart = _cart;

    if (cart == null) return 'Loading…';

    if (cart['can_checkout'] != true) {
      return 'Fix the items marked in red in your cart first.';
    }

    if (_quote == null || _preview == null) return 'Calculating…';

    if (_requiresShipping) {
      if (_shippingAddressId == null) {
        return AppLocalizations.of(context)?.selectShippingAddress ??
            'Select a shipping address.';
      }

      if (_quoteStatus == 'country_not_served') {
        return 'We do not deliver to that address.';
      }

      if (_quoteStatus == 'no_option') {
        return 'No delivery price is set for this order.';
      }

      if (_quoteStatus != 'ok' || _methodId == null) {
        return 'Choose a delivery method.';
      }
    }

    if (_useMembership && _chosen == null) {
      return 'Your membership cannot be used for this order.';
    }

    if (_hasVouchers && _chosen == null) {
      final voucher = _preview?['voucher'] as Map<String, dynamic>?;
      return voucher?['reason'] as String? ??
          'Your vouchers cannot be used for this order.';
    }

    if (_previewIsCurrent && _chosen != null && _total == 0) {
      return Localizations.localeOf(context).languageCode == 'de'
          ? 'Der Bestellwert muss größer als null sein.'
          : 'The order total must be greater than zero.';
    }

    if (_previewIsCurrent &&
        !_fullyCovered &&
        !_methodAvailable(_paymentProvider)) {
      return 'Choose an available payment method.';
    }

    if (!_accepted) {
      return 'Accept the terms to place your order.';
    }

    return null;
  }

  bool get _canPlace =>
      _blocker == null &&
      !_loading &&
      !_placing &&
      !_checkingVoucher &&
      !_refreshing &&
      _previewIsCurrent;

  // ---------- theme helpers ----------

  Color get _primary => Theme.of(context).colorScheme.primary;

  Color get _muted => Theme.of(context).colorScheme.onSurfaceVariant;

  Color get _border => Theme.of(context).colorScheme.outlineVariant;

  Color get _softSurface => Theme.of(context).colorScheme.surfaceContainerLow;

  ShapeBorder _cardShape({bool selected = false}) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(
        color: selected ? _primary : _border,
        width: selected ? 1.5 : 0.8,
      ),
    );
  }

  // ---------- loading ----------

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _voucherInput.dispose();
    super.dispose();
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    ++_refreshRequest;
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final api = _api;

      final results = await Future.wait<Object>([
        api.getCart(),
        api.listAddresses(),
      ]);

      if (!mounted || request != _loadRequest) return;

      setState(() {
        _cart = results[0] as Map<String, dynamic>;
        _addresses = results[1] as List<Map<String, dynamic>>;
        _loading = false;
        _repairSelections();
      });

      await _refresh();
      _loadOwned();
    } on ApiException catch (e) {
      if (!mounted || request != _loadRequest) return;

      setState(() {
        _loading = false;
        _refreshing = false;
        if (_cart == null) _loadError = e.message;
      });

      if (_cart != null) _snack(e.message);
    }
  }

  void _repairSelections() {
    final shipping = _addresses;

    if (!shipping.any((a) => a['id'] == _shippingAddressId)) {
      final defaults = shipping.where((a) => a['is_default'] == true);

      _shippingAddressId = defaults.isNotEmpty
          ? defaults.first['id'] as int
          : (shipping.isEmpty ? null : shipping.first['id'] as int);
    }
  }

  Future<void> _refresh({bool quote = true}) async {
    final request = ++_refreshRequest;
    _quoteNeedsRefresh = quote || _quoteNeedsRefresh;

    setState(() => _refreshing = true);

    try {
      final api = _api;

      final fresh = _quoteNeedsRefresh
          ? await api.shippingQuote(addressId: _shippingAddressId)
          : _quote!;

      if (!mounted || request != _refreshRequest) return;

      final options = ((fresh['options'] as List<dynamic>?) ?? const [])
          .cast<Map<String, dynamic>>();

      var method = _methodId;

      if (!options.any((o) => o['method_id'] == method)) {
        method = options.isEmpty ? null : options.first['method_id'] as int;
      }

      final String paymentSource = _useMembership
          ? 'membership_credit'
          : (_hasVouchers ? 'gift_voucher' : 'transaction');

      final List<String>? voucherCodes = _vouchers.isNotEmpty
          ? [for (final v in _vouchers) v['code'] as String]
          : null;

      final List<int>? voucherIds = _pickedOwned.isNotEmpty
          ? _pickedOwned.toList()
          : null;

      final preview = await api.checkoutPreview(
        addressId: _shippingAddressId,
        methodId: method,
        paymentSource: paymentSource,
        voucherCodes: voucherCodes,
        voucherIds: voucherIds,
      );

      if (!mounted || request != _refreshRequest) return;

      setState(() {
        _quote = fresh;
        _methodId = method;
        _preview = preview;
        _confirmedPreviewRequest = request;
        _quoteNeedsRefresh = false;
        _refreshing = false;

        final membership = preview['membership'] as Map<String, dynamic>?;

        if (_useMembership && membership?['available'] != true) {
          _useMembership = false;
        }
      });
    } on ApiException catch (e) {
      if (!mounted || request != _refreshRequest) return;

      setState(() {
        _refreshing = false;
        _formError = e.message;
      });
    }
  }

  Future<void> _loadOwned() async {
    try {
      final list = await _api.usableVouchers();

      if (!mounted) return;

      setState(() {
        _owned = list;
        _pickedOwned.removeWhere((id) => !list.any((v) => v['id'] == id));
      });

      await _refresh(quote: false);
    } on ApiException {
      // Typing a voucher code remains available if this request fails.
    }
  }

  void _togglePicked(int id, bool picked) {
    final hadMembership = _useMembership;

    if (picked && _pickedOwned.length + _vouchers.length >= 5) {
      setState(() {
        _voucherError = 'You can use up to 5 vouchers per order.';
      });
      return;
    }

    setState(() {
      if (picked) {
        _pickedOwned.add(id);
        _useMembership = false;
        _voucherError = null;
      } else {
        _pickedOwned.remove(id);
      }
    });

    if (picked && hadMembership) {
      _snack(
        'Paying with your membership was switched off: '
        'it cannot be combined with a voucher.',
      );
    }

    _refresh(quote: false);
  }

  Future<void> _addVoucher() async {
    final typed = _voucherInput.text.trim();

    if (typed.isEmpty || _checkingVoucher) return;

    final code = typed.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

    String? problem;

    if (code.length != 16) {
      problem = 'A voucher code has 16 letters and numbers.';
    } else if (_vouchers.any((v) => v['code'] == code)) {
      problem = 'You already added this voucher.';
    } else if (_vouchers.length + _pickedOwned.length >= 5) {
      problem = 'You can use up to 5 vouchers per order.';
    }

    if (problem != null) {
      setState(() => _voucherError = problem);
      return;
    }

    setState(() {
      _checkingVoucher = true;
      _voucherError = null;
    });

    try {
      final result = (await _api.checkVouchers([code])).first;

      if (!mounted) return;

      if (result['ok'] != true) {
        setState(() {
          _checkingVoucher = false;
          _voucherError = result['message'] as String?;
        });
        return;
      }

      final hadMembership = _useMembership;

      setState(() {
        _vouchers.add({
          'code': code,
          'suffix': result['suffix'],
          'balance_cents': result['balance_cents'],
          'expires_at': result['expires_at'],
        });

        _voucherInput.clear();
        _checkingVoucher = false;
        _useMembership = false;
      });

      if (hadMembership) {
        _snack(
          'Paying with your membership was switched off: '
          'it cannot be combined with a voucher.',
        );
      }

      await _refresh(quote: false);
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _checkingVoucher = false;
        _voucherError = e.fieldErrors.isNotEmpty
            ? e.fieldErrors.values.join('\n')
            : e.message;
      });
    }
  }

  void _removeVoucher(int index) {
    setState(() => _vouchers.removeAt(index));
    _refresh(quote: false);
  }

  Future<void> _recheckVouchers() async {
    if (_vouchers.isEmpty) return;

    final codes = _vouchers.map((v) => v['code'] as String).toList();

    try {
      final results = await _api.checkVouchers(codes);

      if (!mounted ||
          !listEquals(codes, [
            for (final v in _vouchers) v['code'] as String,
          ])) {
        return;
      }

      setState(() {
        final kept = <Map<String, dynamic>>[];

        for (var i = 0; i < codes.length && i < results.length; i++) {
          if (results[i]['ok'] == true) {
            kept.add({
              'code': codes[i],
              'suffix': results[i]['suffix'],
              'balance_cents': results[i]['balance_cents'],
              'expires_at': results[i]['expires_at'],
            });
          } else {
            _voucherError =
                'Voucher •••• ${results[i]['suffix']}: '
                '${results[i]['message']}';
          }
        }

        _vouchers
          ..clear()
          ..addAll(kept);
      });

      await _refresh(quote: false);
    } on ApiException {
      // The next attempt will show the current server response.
    }
  }

  void _chooseMembership() {
    final hadVouchers = _hasVouchers;

    setState(() {
      _useMembership = true;
      _vouchers.clear();
      _pickedOwned.clear();
      _voucherError = null;
    });

    if (hadVouchers) {
      _snack(
        'Vouchers cannot be combined with membership credit. '
        'Your vouchers were removed from this order.',
      );
    }

    _refresh(quote: false);
  }

  // ---------- reusable UI ----------

  Widget _heading(String text) {
    final theme = Theme.of(context);

    IconData icon;
    if (text.toLowerCase().contains('order') ||
        text.toLowerCase().contains('bestellung')) {
      icon = Icons.shopping_bag_outlined;
    } else if (text.toLowerCase().contains('delivery') ||
        text.toLowerCase().contains('shipping') ||
        text.toLowerCase().contains('liefer')) {
      icon = Icons.local_shipping_outlined;
    } else if (text.toLowerCase().contains('payment') ||
        text.toLowerCase().contains('pay') ||
        text.toLowerCase().contains('zahlung')) {
      icon = Icons.account_balance_wallet_outlined;
    } else if (text.toLowerCase().contains('voucher') ||
        text.toLowerCase().contains('gutschein')) {
      icon = Icons.card_giftcard_outlined;
    } else {
      icon = Icons.receipt_outlined;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 25, bottom: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: _primary),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorText(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline,
            size: 16,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _choice({
    Key? key,
    required bool selected,
    required VoidCallback? onTap,
    required Widget title,
    Widget? subtitle,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 9),
      elevation: selected ? 1 : 0,
      color: selected
          ? scheme.primary.withValues(alpha: 0.055)
          : scheme.surface,
      shape: _cardShape(selected: selected),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 21,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle(
                      style: theme.textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      child: title,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      DefaultTextStyle(
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        child: subtitle,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 10), trailing],
            ],
          ),
        ),
      ),
    );
  }

  // ---------- product list ----------

  List<Widget> _itemRows() {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final saleColor = theme.colorScheme.primary;

    return [
      for (final item in _items)
        Builder(
          key: ValueKey(item['id']),
          builder: (context) {
            final discounted = _itemHasProductDiscount(item);
            final unitPrice = _valueCents(item['unit_price_cents']);
            final originalUnitPrice = _valueCents(
              item['unit_original_price_cents'],
            );
            final lineTotal = _valueCents(item['line_total_cents']);
            final originalLineTotal = _valueCents(
              item['line_original_total_cents'],
            );
            final quantity = _valueCents(item['quantity']);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: _softSurface,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.65,
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: ProductImage(url: item['image_url'] as String?),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['name'] as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        if ((item['pack'] as String?)?.isNotEmpty == true) ...[
                          const SizedBox(height: 3),
                          Text(
                            item['pack'] as String,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '$quantity × ${formatCents(unitPrice)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                            if (discounted && originalUnitPrice > unitPrice)
                              Text(
                                formatCents(originalUnitPrice),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: muted,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                          ],
                        ),
                        if (discounted) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: saleColor.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'PRODUCT DISCOUNT',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: saleColor,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.25,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (item['issue'] == null) ...[
                        Text(
                          formatCents(lineTotal),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (discounted && originalLineTotal > lineTotal)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              formatCents(originalLineTotal),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ),
                      ] else
                        Text(
                          'Problem',
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
    ];
  }

  // ---------- delivery ----------

  String? _hint(Map<String, dynamic> option) {
    final next = option['next_band'] as Map<String, dynamic>?;

    if (next == null) return null;

    final remaining = formatCents(next['remaining_cents'] as int);

    return next['price_cents'] == 0
        ? 'Spend $remaining more for free shipping.'
        : 'Spend $remaining more and shipping drops to '
              '${formatCents(next['price_cents'] as int)}.';
  }

  List<Widget> _methodChoices() {
    final status = _quoteStatus;
    final country = _quote?['country_code'] as String?;
    final theme = Theme.of(context);

    if (status == 'ok') {
      return [
        for (final o in _options)
          _choice(
            key: ValueKey('m${o['method_id']}'),
            selected: _methodId == o['method_id'],
            onTap: _placing
                ? null
                : () {
                    setState(() {
                      _methodId = o['method_id'] as int;
                    });

                    _refresh(quote: false);
                  },
            title: Text(o['name'] as String),
            subtitle: _hint(o) == null ? null : Text(_hint(o)!),
            trailing: Text(
              o['free'] == true ? 'Free' : formatCents(o['price_cents'] as int),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
      ];
    }

    if (status == 'needs_address') {
      return [
        Text(
          'Choose or add a delivery address to see the delivery methods.',
          style: theme.textTheme.bodySmall,
        ),
      ];
    }

    if (status == 'country_not_served') {
      return [
        _errorText(
          'We do not deliver to '
          '${country == null ? 'that country' : countryName(country)} yet.',
        ),
      ];
    }

    if (status == 'no_option') {
      return [
        _errorText(
          'No delivery price is set for this order. Please contact support.',
        ),
      ];
    }

    return const [];
  }

  List<Widget> _deliverySection() {
    final l10n = AppLocalizations.of(context);
    final shipping = _addresses;

    return [
      _heading(l10n?.shippingAddress ?? 'Delivery address'),

      if (shipping.isEmpty)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _softSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.location_on_outlined, color: _muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n?.addDeliveryAddress ??
                      'Add the address we should deliver to.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),

      for (final a in shipping)
        _choice(
          key: ValueKey('s${a['id']}'),
          selected: _shippingAddressId == a['id'],
          onTap: _placing
              ? null
              : () {
                  setState(() {
                    _shippingAddressId = a['id'] as int;
                  });

                  _refresh();
                },
          title: Text(a['recipient'] as String),
          subtitle: Text(addressOneLine(a)),
          trailing: a['is_default'] == true
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _softSurface,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'Default',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                )
              : null,
        ),

      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _placing ? null : _addAddress,
          icon: const Icon(Icons.add, size: 18),
          label: Text(l10n?.addDeliveryAddress ?? 'Add delivery address'),
        ),
      ),

      if (_serverErrors['shipping_address_id'] != null)
        _errorText(_serverErrors['shipping_address_id']!),

      _heading(l10n?.shippingMethod ?? 'Delivery method'),

      if (_refreshing) const LinearProgressIndicator(),

      ..._methodChoices(),

      if (_serverErrors['shipping_method_id'] != null)
        _errorText(_serverErrors['shipping_method_id']!),
    ];
  }

  // ---------- payment ----------

  List<Widget> _paymentProviders() {
    final l10n = AppLocalizations.of(context);
    final covered = _fullyCovered;
    return [
      _heading(l10n?.checkoutPaymentProvider ?? 'Additional Payment Method'),
      if (covered)
        Text(l10n?.checkoutPaymentCovered ?? 'Your order is fully covered.'),
      for (final provider in PaymentProvider.values)
        Semantics(
          selected: _methodAvailable(provider) && _paymentProvider == provider,
          inMutuallyExclusiveGroup: true,
          child: Opacity(
            opacity: _noBalance || !_methodAvailable(provider) ? 0.45 : 1,
            child: _choice(
              selected:
                  _methodAvailable(provider) && _paymentProvider == provider,
              onTap:
                  _placing ||
                      !_previewIsCurrent ||
                      _chosen == null ||
                      _noBalance ||
                      !_methodAvailable(provider)
                  ? null
                  : () => setState(() => _paymentProvider = provider),
              title: Text(
                provider == PaymentProvider.paypal
                    ? (l10n?.payPal ?? 'PayPal')
                    : (l10n?.payNormally ?? 'Pay Normally'),
              ),
              subtitle: !_methodAvailable(provider)
                  ? Text(
                      provider == PaymentProvider.paypal
                          ? l10n?.checkoutPayPalUnavailable ??
                                'PayPal is unavailable on this shop.'
                          : Localizations.localeOf(context).languageCode == 'de'
                          ? 'Diese Zahlungsmethode ist nicht verfügbar.'
                          : 'This payment method is unavailable.',
                    )
                  : null,
              trailing: Icon(
                provider == PaymentProvider.paypal
                    ? Icons.account_balance_wallet_outlined
                    : Icons.credit_card_outlined,
                color: _paymentProvider == provider ? _primary : _muted,
                size: 23,
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _paymentSection() {
    final l10n = AppLocalizations.of(context);
    final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');

    final m = _membership;
    final preview = _preview;

    if (m == null || preview == null || m['discount_percent'] == null) {
      return [
        _choice(
          selected: false,
          onTap: null,
          title: Text(l10n?.payWithMembership ?? 'Pay with Membership'),
        ),
      ];
    }

    final available = m['available'] == true;
    final pricing = m['pricing'] as Map<String, dynamic>?;
    final balance = (m['balance_cents'] as num).toInt();
    final percent = m['discount_percent'] as num;

    String line() {
      if (!available || pricing == null) {
        return (m['reason'] as String?) ?? 'Not available for this order.';
      }

      final credit = (pricing['credit_cents'] as num).toInt();
      final pay = (pricing['pay_cents'] as num).toInt();
      final total = formatCents((pricing['total_cents'] as num).toInt());
      final left = formatCents(balance - credit);

      if (isDe) {
        return pay == 0
            ? 'Gesamtbetrag $total, vollständig aus Ihrem Guthaben. '
                  'Verbleibendes Guthaben: $left.'
            : '${formatCents(credit)} aus Ihrem Guthaben, '
                  '${formatCents(pay)} anderweitig zu zahlen. '
                  'Verbleibend: $left.';
      }

      return pay == 0
          ? 'Total $total, all from your credit. Credit left: $left.'
          : '${formatCents(credit)} from your credit, '
                '${formatCents(pay)} to pay another way. '
                'Credit left: $left.';
    }

    return [
      _choice(
        selected: _useMembership,
        onTap: _placing || (!available && !_useMembership)
            ? null
            : () {
                if (_useMembership) {
                  setState(() => _useMembership = false);
                  _refresh(quote: false);
                } else {
                  _chooseMembership();
                }
              },
        title: Text(
          '${l10n?.payWithMembership ?? 'Pay with my membership'} '
          '· ${formatPercent(percent)}% ${isDe ? 'Rabatt' : 'off'}',
        ),
        subtitle: Text(line()),
        trailing: Icon(
          Icons.workspace_premium_outlined,
          color: available ? _primary : _muted,
          size: 23,
        ),
      ),

      _productDiscountMembershipNotice(),

      if (_serverErrors['pay_with_membership'] != null)
        _errorText(_serverErrors['pay_with_membership']!),
    ];
  }

  Widget _productDiscountMembershipNotice() {
    if (!_useMembership || !_hasProductDiscountedItems) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 3, bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 19,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isDe
                  ? 'Mitgliederrabatte gelten nicht zusätzlich für bereits reduzierte Produkte. Der vorhandene Produktrabatt bleibt erhalten. Ihr Mitgliedsguthaben kann weiterhin zur Bezahlung dieser Produkte verwendet werden.'
                  : 'Membership discounts do not apply to products that already have a product discount. Their existing product discounts remain applied. You can still use your membership credit to pay for these products.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- vouchers ----------

  List<Widget> _voucherSection() {
    final theme = Theme.of(context);

    final l10n = AppLocalizations.of(context);
    final widgets = <Widget>[
      _heading(l10n?.checkoutPayWithVouchers ?? 'Pay with Vouchers'),
    ];

    if (!_vouchersAllowed) {
      return [
        ...widgets,
        Text(
          'Vouchers can only pay for products. Remove gift vouchers and '
          'memberships from your cart to use a voucher.',
          style: theme.textTheme.bodySmall,
        ),
      ];
    }

    if (_useMembership) {
      return [
        ...widgets,
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: _softSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            l10n?.checkoutVoucherMembershipConflict ??
                'Turn off membership credit above to use a voucher.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ];
    }

    if (_owned.isNotEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Text(
            'Your vouchers',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );

      for (final v in _owned) {
        final id = v['id'] as int;
        final expires = v['expires_at'] as String?;
        final selected = _pickedOwned.contains(id);

        widgets.add(
          Card(
            key: ValueKey('own$id'),
            margin: const EdgeInsets.only(bottom: 8),
            elevation: selected ? 1 : 0,
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.05)
                : theme.colorScheme.surface,
            shape: _cardShape(selected: selected),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              value: selected,
              onChanged: _placing
                  ? null
                  : (picked) => _togglePicked(id, picked ?? false),
              secondary: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.card_giftcard_outlined,
                  color: _primary,
                  size: 21,
                ),
              ),
              title: Text(
                'Voucher •••• ${v['suffix']}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  'Balance ${formatCents((v['balance_cents'] as num).toInt())}'
                  '${expires == null ? '' : ' · valid until ${expires.substring(0, 10)}'}',
                ),
              ),
              controlAffinity: ListTileControlAffinity.trailing,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 5,
              ),
            ),
          ),
        );
      }
    }

    for (var i = 0; i < _vouchers.length; i++) {
      final v = _vouchers[i];
      final expires = v['expires_at'] as String?;

      widgets.add(
        Card(
          key: ValueKey(v['code']),
          margin: const EdgeInsets.only(bottom: 8),
          elevation: 0,
          shape: _cardShape(),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _primary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                Icons.card_giftcard_outlined,
                color: _primary,
                size: 21,
              ),
            ),
            title: Text(
              'Voucher •••• ${v['suffix']}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Balance ${formatCents((v['balance_cents'] as num).toInt())}'
              '${expires == null ? '' : ' · valid until ${expires.substring(0, 10)}'}',
            ),
            trailing: IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close, size: 20),
              onPressed: _placing ? null : () => _removeVoucher(i),
            ),
          ),
        ),
      );
    }

    widgets.add(
      Container(
        margin: const EdgeInsets.only(top: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _softSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _voucherInput,
                enabled: !_placing && !_checkingVoucher,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => _addVoucher(),
                decoration: const InputDecoration(
                  labelText: 'Voucher code',
                  hintText: 'XXXX-XXXX-XXXX-XXXX',
                  isDense: true,
                  filled: true,
                ),
              ),
            ),
            const SizedBox(width: 9),
            SizedBox(
              height: 48,
              child: FilledButton.tonal(
                onPressed: _placing || _checkingVoucher ? null : _addVoucher,
                child: _checkingVoucher
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Add'),
              ),
            ),
          ],
        ),
      ),
    );

    final error = _voucherError ?? _serverErrors['voucher_codes'];

    if (error != null) {
      widgets.add(_errorText(error));
    }

    return widgets;
  }

  // ---------- addresses ----------

  Future<void> _addAddress() async {
    final known = _addresses.map((a) => a['id']).toSet();

    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddressFormScreen(defaultRecipient: _fullName, api: _api),
      ),
    );

    if (saved != true || !mounted) return;

    try {
      final fresh = await _api.listAddresses();

      if (!mounted) return;

      setState(() {
        _addresses = fresh;

        final created = fresh.where((a) => !known.contains(a['id'])).toList();

        if (created.isNotEmpty) {
          _shippingAddressId = created.first['id'] as int;
        }

        _repairSelections();
      });

      await _refresh();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  // ---------- placing the order ----------

  Future<void> _place() async {
    if (!_canPlace) return;

    setState(() {
      _placing = true;
      _formError = null;
      _serverErrors = {};
    });

    final body = <String, dynamic>{
      'checkout_key': _checkoutKey,
      'expected_total_cents': _total,
      'expected_pay_cents': _toPay,
      if (!_fullyCovered) 'payment_method': _paymentProvider.name,
      'accept_terms': true,
      'payment_source': _useMembership
          ? 'membership_credit'
          : (_hasVouchers ? 'gift_voucher' : 'transaction'),
      'pay_with_membership': _useMembership,
      if (_vouchers.isNotEmpty)
        'voucher_codes': [for (final v in _vouchers) v['code']],
      if (_pickedOwned.isNotEmpty) 'voucher_ids': _pickedOwned.toList(),
      if (_requiresShipping) 'shipping_address_id': _shippingAddressId,
      if (_requiresShipping) 'shipping_method_id': _methodId,
    };

    try {
      final data = await _api.placeOrder(body);

      if (!mounted) return;

      CartState.instance.refresh();

      final notifications =
          (data['notifications'] as List<dynamic>?)
              ?.whereType<String>()
              .where((message) => message.trim().isNotEmpty)
              .toList() ??
          [];

      if (notifications.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(notifications.join('\n\n')),
            duration: const Duration(seconds: 6),
          ),
        );
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OrderPlacedScreen(
            order: data['order'] as Map<String, dynamic>,
            user: widget.user,
            api: widget.api,
            notifications:
                ((data['notifications'] as List<dynamic>?) ?? const [])
                    .map((value) => value.toString())
                    .toList(),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;

      final errs = e.fieldErrors;
      final changed = errs['total_cents'];

      if (errs.containsKey('expected_pay_cents') ||
          errs.containsKey('payment_method')) {
        setState(() => _placing = false);
        await _refresh();
        if (mounted) _snack(e.message);
        return;
      }

      if (changed != null) {
        setState(() => _placing = false);

        await _load();

        if (mounted) {
          _snack(
            'The total changed to '
            '${formatCents(int.tryParse(changed) ?? _total)}. '
            'Please review your order and place it again.',
          );
        }

        return;
      }

      setState(() {
        _serverErrors = errs;
        _formError = errs['cart'] ?? (errs.isEmpty ? e.message : null);
        _placing = false;
      });

      if (errs.containsKey('voucher_codes')) {
        setState(() {
          _voucherError = errs['voucher_codes'];
        });

        _refresh(quote: false);
        _recheckVouchers();
        _loadOwned();
      }

      if (errs.containsKey('cart') ||
          errs.containsKey('pay_with_membership') ||
          errs.containsKey('payment_source')) {
        _load();
      }
    }
  }

  // ---------- order summary ----------

  Widget _summary() {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');

    Widget priceRow(
      String label,
      String value, {
      bool bold = false,
      bool discount = false,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: bold
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: discount ? theme.colorScheme.primary : null,
                fontWeight: bold || discount
                    ? FontWeight.w700
                    : FontWeight.normal,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: theme.brightness == Brightness.light ? 0.035 : 0,
            ),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 12),
            child: Column(
              children: [
                if (_productDiscount > 0) ...[
                  priceRow(
                    isDe
                        ? 'Artikel vor Produktrabatten'
                        : 'Items before product discounts',
                    formatCents(_originalGoods),
                  ),
                  priceRow(
                    isDe ? 'Produktrabatte' : 'Product discounts',
                    '−${formatCents(_productDiscount)}',
                    discount: true,
                  ),
                ] else
                  priceRow(isDe ? 'Artikel' : 'Items', formatCents(_goods)),

                if (_discount > 0)
                  priceRow(
                    isDe ? 'Mitgliederrabatt' : 'Member discount',
                    '−${formatCents(_discount)}',
                    discount: true,
                  ),

                if (_requiresShipping)
                  priceRow(
                    l10n?.shipping ?? 'Shipping',
                    _methodId == null
                        ? '–'
                        : (_shipping == 0
                              ? (l10n?.shippingFree ?? 'Free')
                              : formatCents(_shipping)),
                  ),

                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Divider(
                    height: 1,
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),

                priceRow(
                  l10n?.total ?? 'Total',
                  formatCents(_total),
                  bold: true,
                ),

                if (_credit > 0) ...[
                  const SizedBox(height: 4),
                  priceRow(
                    isDe ? 'Aus Ihrem Guthaben' : 'From your membership credit',
                    '−${formatCents(_credit)}',
                    discount: true,
                  ),
                  priceRow(
                    _toPay == 0
                        ? (isDe
                              ? 'Nichts mehr zu zahlen'
                              : 'Nothing left to pay')
                        : (isDe ? 'Jetzt zu zahlen' : 'To pay now'),
                    formatCents(_toPay),
                    bold: true,
                  ),
                ],

                if (_voucherApplied > 0) ...[
                  const SizedBox(height: 4),
                  priceRow(
                    isDe ? 'Aus Ihren Gutscheinen' : 'From your vouchers',
                    '−${formatCents(_voucherApplied)}',
                    discount: true,
                  ),
                  priceRow(
                    _toPay == 0
                        ? (isDe
                              ? 'Nichts mehr zu zahlen'
                              : 'Nothing left to pay')
                        : (isDe ? 'Jetzt zu zahlen' : 'To pay now'),
                    formatCents(_toPay),
                    bold: true,
                  ),
                ],
              ],
            ),
          ),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.07),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _credit > 0 || _voucherApplied > 0
                            ? (isDe ? 'Noch zu zahlen' : 'Remaining to pay')
                            : (l10n?.total ?? 'Total'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatCents(
                          _credit > 0 || _voucherApplied > 0 ? _toPay : _total,
                        ),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.verified_user_outlined,
                  color: theme.colorScheme.primary,
                  size: 21,
                ),
                const SizedBox(width: 6),
                Text(
                  isDe ? 'Inkl. MwSt.' : 'VAT included',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n?.vatNotice ??
                    'All prices include VAT. The VAT breakdown is shown on your order.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- body ----------

  Widget _body() {
    final l10n = AppLocalizations.of(context);
    final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(onPressed: _load, child: Text(l10n?.retry ?? 'Retry')),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n?.cartEmpty ?? 'Your cart is empty.'),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n?.back ?? 'Back'),
            ),
          ],
        ),
      );
    }

    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 5, 16, 30),
      children: [
        _heading(isDe ? 'Ihre Bestellung' : 'Your order'),

        ..._itemRows(),

        if (_cart?['can_checkout'] != true)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isDe
                        ? 'Einige Artikel in Ihrem Warenkorb können nicht bestellt werden.'
                        : 'Some items in your cart cannot be ordered.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(isDe ? 'Zurück zum Warenkorb' : 'Back to cart'),
                ),
              ],
            ),
          ),

        if (_requiresShipping) ..._deliverySection(),

        _heading(
          l10n?.checkoutCreditPayment ?? 'Membership and Voucher Payment',
        ),
        ..._paymentSection(),
        ..._voucherSection(),
        ..._paymentProviders(),

        _heading(l10n?.orderSummary ?? 'Order summary'),

        _summary(),

        const SizedBox(height: 14),

        Material(
          color: _softSurface,
          borderRadius: BorderRadius.circular(12),
          child: CheckboxListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 5,
            ),
            controlAffinity: ListTileControlAffinity.leading,
            value: _accepted,
            onChanged: _placing
                ? null
                : (v) => setState(() => _accepted = v ?? false),
            title: Text(
              l10n?.termsAndConditions ??
                  'I accept the terms and conditions and the cancellation policy.',
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),

        if (_serverErrors['accept_terms'] != null)
          _errorText(_serverErrors['accept_terms']!),

        if (_formError != null) ...[
          _errorText(_formError!),

          if (_serverErrors.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                isDe
                    ? 'Sie können bedenkenlos erneut bestellen: Dieselbe Bestellung wird nie doppelt angelegt.'
                    : 'You can safely press the button again: the same order is never created twice.',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );
  }

  // ---------- bottom checkout action ----------

  Widget? _bottomBar() {
    if (_loading || _cart == null || _items.isEmpty) {
      return null;
    }

    final blocker = _blocker;
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.outlineVariant,
                width: 0.7,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (blocker != null && !_placing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Text(
                    blocker,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),

              SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: _canPlace ? _place : null,
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: _placing
                      ? const SizedBox(
                          height: 21,
                          width: 21,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _placeOrderText(context),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatCents(
                                _credit > 0 || _voucherApplied > 0
                                    ? _toPay
                                    : _total,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDe = l10n?.localeName.startsWith('de') ?? false;

    // While the order is being sent, leaving would hide whether it worked.
    return PopScope(
      canPop: !_placing,
      child: Scaffold(
        appBar: AppHeader(
          title: l10n?.checkout ?? 'Checkout',
          subtitle: isDe ? 'Sichere Kasse' : 'Secure Checkout',
          user: widget.user,
          showBackButton: !_placing,
        ),
        body: _body(),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }
}
