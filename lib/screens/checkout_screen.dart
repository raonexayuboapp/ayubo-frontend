import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/cart_state.dart';
import '../services/payment_provider.dart';
import '../services/snackbar_service.dart';
import '../theme/app_theme.dart';
import '../utils/address_text.dart';
import '../utils/countries.dart';
import '../utils/money.dart';
import '../utils/request_key.dart';
import '../widgets/app_header.dart';
import '../widgets/app_empty_state.dart';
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
  bool _loadingOwned = true;
  bool _ownedLoadFailed = false;
  int _ownedRequest = 0;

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

  Set<String> get _voucherCodes => {
    for (final voucher in _vouchers) voucher['code'] as String,
    for (final voucher in _owned)
      if (_pickedOwned.contains(voucher['id']) &&
          voucher['checkout_code'] is String)
        voucher['checkout_code'] as String,
  };

  List<int> get _voucherIds {
    final codeBackedIds = {
      for (final voucher in _owned)
        if (voucher['checkout_code'] is String) voucher['id'] as int,
    };
    return _pickedOwned.where((id) => !codeBackedIds.contains(id)).toList();
  }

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

  Color get _goldOutline => AppTheme.goldAccent(
    context,
  ).withValues(alpha: AppTheme.isDark(context) ? 0.46 : 0.42);

  Color get _softSurface => Theme.of(context).colorScheme.surfaceContainerLow;

  ShapeBorder _cardShape({bool selected = false}) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(
        color: selected ? _goldOutline.withValues(alpha: 0.9) : _border,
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
    SnackbarService.showMessage(text, context: context);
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
      if (!mounted || request != _loadRequest) return;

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

      final voucherCodes = _voucherCodes;
      final voucherIds = _voucherIds;

      final preview = await api.checkoutPreview(
        addressId: _shippingAddressId,
        methodId: method,
        paymentSource: paymentSource,
        voucherCodes: voucherCodes.isEmpty ? null : voucherCodes.toList(),
        voucherIds: voucherIds.isEmpty ? null : voucherIds,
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
    final request = ++_ownedRequest;
    final load = _loadRequest;
    setState(() {
      _loadingOwned = true;
      _ownedLoadFailed = false;
    });

    final available = <int, Map<String, dynamic>>{};
    bool isCurrent() =>
        mounted && request == _ownedRequest && load == _loadRequest;

    try {
      final owned = await _api.usableVouchers();
      if (!isCurrent()) return;
      for (final voucher in owned) {
        available[voucher['id'] as int] = voucher;
      }

      // The checkout endpoint only returns owned vouchers. The wallet also
      // includes purchases whose codes the buyer can redeem without claiming.
      var page = 1;
      var totalPages = 1;
      do {
        final wallet = await _api.listVouchers(page: page);
        if (!isCurrent()) return;
        totalPages =
            ((wallet['meta'] as Map?)?['total_pages'] as num?)?.toInt() ?? 1;
        final vouchers = (wallet['vouchers'] as List)
            .cast<Map<String, dynamic>>();
        for (final voucher in vouchers) {
          final id = voucher['id'] as int;
          if (available.containsKey(id) ||
              voucher['kind'] != 'gift_voucher' ||
              voucher['state'] != 'active' ||
              voucher['currency'] != 'EUR' ||
              _valueCents(voucher['balance_cents']) <= 0) {
            continue;
          }
          final detail = await _api.getVoucher(id);
          if (!isCurrent()) return;
          final code = (detail['code'] as String?)?.toUpperCase().replaceAll(
            RegExp(r'[^A-Z0-9]'),
            '',
          );
          if (detail['state'] == 'active' &&
              code != null &&
              code.length == 16) {
            available[id] = {...detail, 'checkout_code': code}..remove('code');
          }
        }
        page++;
      } while (page <= totalPages);

      final list = available.values.toList();

      setState(() {
        _owned = list;
        _loadingOwned = false;
        _pickedOwned.removeWhere((id) => !list.any((v) => v['id'] == id));
      });

      await _refresh(quote: false);
    } on ApiException {
      if (!isCurrent()) return;
      setState(() {
        if (_owned.isEmpty) _owned = available.values.toList();
        _loadingOwned = false;
        _ownedLoadFailed = true;
      });
    }
  }

  void _togglePicked(int id, bool picked) {
    final hadMembership = _useMembership;

    final voucher = _owned.firstWhere((v) => v['id'] == id);
    final duplicate = _vouchers.indexWhere(
      (v) => v['code'] == voucher['checkout_code'],
    );
    if (picked &&
        duplicate < 0 &&
        _pickedOwned.length + _vouchers.length >= 5) {
      setState(() {
        _voucherError = 'You can use up to 5 vouchers per order.';
      });
      return;
    }

    setState(() {
      if (picked) {
        if (duplicate >= 0) _vouchers.removeAt(duplicate);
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
    } else if (_voucherCodes.contains(code)) {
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

  Widget _iconBadge(IconData icon, {bool accent = false}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: accent
            ? Color.alphaBlend(
                AppTheme.brandGold.withValues(alpha: 0.13),
                colors.surface,
              )
            : _softSurface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent ? _goldOutline : _border),
      ),
      child: Icon(icon, size: 18, color: _primary),
    );
  }

  Widget _heading(String text, IconData icon) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            _iconBadge(icon, accent: true),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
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
      elevation: 0,
      color: selected
          ? Color.alphaBlend(
              AppTheme.brandGold.withValues(alpha: 0.09),
              scheme.surface,
            )
          : scheme.surface,
      shape: _cardShape(selected: selected),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? scheme.primary : scheme.surface,
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outline,
                    width: 1.4,
                  ),
                ),
                child: selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: scheme.onPrimary,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle(
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                      child: title,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      DefaultTextStyle(
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                        child: subtitle,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: trailing,
                  ),
                ),
              ],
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
    final isDe = Localizations.localeOf(context).languageCode == 'de';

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

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    color: _softSurface,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ProductImage(url: item['image_url'] as String?),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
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
                              isDe ? 'Produktrabatt' : 'Product discount',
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
                  Flexible(
                    child: Column(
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
      _heading(
        l10n?.shippingAddress ?? 'Delivery address',
        Icons.location_on_outlined,
      ),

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
                    l10n?.defaultAddress ?? 'Default',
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
    ];
  }

  List<Widget> _shippingMethodSection() {
    final l10n = AppLocalizations.of(context);
    return [
      _heading(
        l10n?.shippingMethod ?? 'Delivery method',
        Icons.local_shipping_outlined,
      ),

      if (_refreshing) const LinearProgressIndicator(),

      ..._methodChoices(),

      if (_serverErrors['shipping_method_id'] != null)
        _errorText(_serverErrors['shipping_method_id']!),
    ];
  }

  // ---------- payment ----------

  List<Widget> _paymentProviders() {
    final l10n = AppLocalizations.of(context);
    final isDe = Localizations.localeOf(context).languageCode == 'de';
    final covered = _fullyCovered;
    return [
      _heading(
        l10n?.checkoutPaymentProvider ?? 'Additional Payment Method',
        Icons.account_balance_wallet_outlined,
      ),
      if (covered)
        Text(l10n?.checkoutPaymentCovered ?? 'Your order is fully covered.'),
      for (final provider in PaymentProvider.values)
        Semantics(
          selected: _methodAvailable(provider) && _paymentProvider == provider,
          inMutuallyExclusiveGroup: true,
          child: Opacity(
            opacity: _noBalance || !_methodAvailable(provider) ? 0.70 : 1,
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
                          : isDe
                          ? 'Diese Zahlungsmethode ist nicht verfügbar.'
                          : 'This payment method is unavailable.',
                    )
                  : Text(switch (provider) {
                      PaymentProvider.paypal =>
                        isDe
                            ? 'Freigabe direkt bei PayPal.'
                            : 'Approve your payment on PayPal.',
                      PaymentProvider.standard =>
                        isDe
                            ? 'Mit der regulären Zahlung fortfahren.'
                            : 'Continue with standard payment.',
                    }),
              trailing: _iconBadge(
                provider == PaymentProvider.paypal
                    ? Icons.account_balance_wallet_outlined
                    : Icons.credit_card_outlined,
                accent: _paymentProvider == provider,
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
        trailing: _iconBadge(
          Icons.workspace_premium_outlined,
          accent: _useMembership,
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
    final isDe = Localizations.localeOf(context).languageCode == 'de';
    String voucherDetails(int balance, String? expiry) {
      final amount = formatCents(balance);
      final validUntil = isDe ? 'gültig bis' : 'valid until';
      return '${isDe ? 'Guthaben' : 'Balance'} $amount'
          '${expiry == null ? '' : ' · $validUntil ${expiry.split(RegExp(r"[ T]")).first}'}';
    }

    final widgets = <Widget>[
      _heading(
        l10n?.checkoutPayWithVouchers ?? 'Pay with Vouchers',
        Icons.card_giftcard_outlined,
      ),
    ];

    final allowed = _vouchersAllowed;
    if (!allowed) {
      widgets.add(
        Text(
          isDe
              ? 'Mit Gutscheinen können nur Produkte bezahlt werden. Entfernen Sie Geschenkgutscheine und Mitgliedschaften aus dem Warenkorb, um einen Gutschein einzulösen.'
              : 'Vouchers can only pay for products. Remove gift vouchers and '
                    'memberships from your cart to use a voucher.',
          style: theme.textTheme.bodySmall,
        ),
      );
    } else if (_useMembership) {
      widgets.add(
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: _softSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            isDe
                ? 'Wenn Sie einen Ihrer Gutscheine auswählen, wird die Zahlung mit Mitgliedsguthaben deaktiviert. Schalten Sie das Mitgliedsguthaben aus, um einen Code einzugeben.'
                : 'Selecting one of your vouchers turns off membership credit. Turn off membership credit to enter a code.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      );
    }

    widgets.add(
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(
          isDe ? 'Ihre verfügbaren Gutscheine' : 'Your available vouchers',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );

    if (_loadingOwned) {
      widgets.add(const LinearProgressIndicator());
    } else if (_ownedLoadFailed) {
      widgets.addAll([
        Text(
          isDe
              ? 'Ihre Gutscheine konnten nicht geladen werden.'
              : 'Could not load your vouchers.',
          style: theme.textTheme.bodySmall,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _placing ? null : _loadOwned,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l10n?.retry ?? 'Retry'),
          ),
        ),
      ]);
    } else if (_owned.isEmpty) {
      widgets.add(
        Text(
          isDe ? 'Keine verfügbaren Gutscheine.' : 'No available vouchers.',
          style: theme.textTheme.bodySmall?.copyWith(color: _muted),
        ),
      );
    }

    if (_owned.isNotEmpty) {
      if (allowed) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              isDe
                  ? 'Wählen Sie bis zu fünf Gutscheine pro Bestellung aus.'
                  : 'Select up to five vouchers per order.',
              style: theme.textTheme.bodySmall?.copyWith(color: _muted),
            ),
          ),
        );
      }

      for (final v in _owned) {
        final id = v['id'] as int;
        final expires = v['expires_at'] as String?;
        final selected = _pickedOwned.contains(id);

        widgets.add(
          Card(
            key: ValueKey('own$id'),
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 0,
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.05)
                : theme.colorScheme.surface,
            shape: _cardShape(selected: selected),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              value: selected,
              onChanged: _placing || !allowed
                  ? null
                  : (picked) => _togglePicked(id, picked ?? false),
              secondary: _iconBadge(
                Icons.card_giftcard_outlined,
                accent: selected,
              ),
              title: Text(
                '${isDe ? 'Gutschein' : 'Voucher'} •••• ${v['suffix']}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  voucherDetails((v['balance_cents'] as num).toInt(), expires),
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

    if (!allowed || _useMembership) return widgets;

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
            leading: _iconBadge(Icons.card_giftcard_outlined, accent: true),
            title: Text(
              '${isDe ? 'Gutschein' : 'Voucher'} •••• ${v['suffix']}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              voucherDetails((v['balance_cents'] as num).toInt(), expires),
            ),
            trailing: IconButton(
              tooltip: l10n?.remove ?? 'Remove',
              icon: const Icon(Icons.close, size: 20),
              onPressed: _placing ? null : () => _removeVoucher(i),
            ),
          ),
        ),
      );
    }

    widgets.add(
      LayoutBuilder(
        builder: (context, constraints) {
          final inline =
              constraints.maxWidth >=
              310 * MediaQuery.textScalerOf(context).scale(14) / 14;
          final field = TextField(
            controller: _voucherInput,
            enabled: !_placing && !_checkingVoucher,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _addVoucher(),
            decoration: InputDecoration(
              labelText: l10n?.voucherCode ?? 'Voucher code',
              hintText: 'XXXX-XXXX-XXXX-XXXX',
              filled: true,
              fillColor: _softSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: _goldOutline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: _goldOutline),
              ),
            ),
          );
          final apply = OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              foregroundColor: _primary,
              side: BorderSide(color: _goldOutline),
              shape: const StadiumBorder(),
            ),
            onPressed: _placing || _checkingVoucher ? null : _addVoucher,
            child: _checkingVoucher
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n?.add ?? 'Add'),
          );

          if (inline) {
            return Row(
              children: [
                Expanded(child: field),
                const SizedBox(width: 10),
                apply,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: apply),
            ],
          );
        },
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

    final voucherCodes = _voucherCodes;
    final voucherIds = _voucherIds;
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
      if (voucherCodes.isNotEmpty) 'voucher_codes': voucherCodes.toList(),
      if (voucherIds.isNotEmpty) 'voucher_ids': voucherIds,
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

      if (notifications.isNotEmpty) {
        SnackbarService.show(
          SnackBar(
            content: Text(notifications.join('\n\n')),
            duration: const Duration(seconds: 6),
          ),
        );
      }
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
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: bold || discount ? theme.colorScheme.primary : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontWeight: bold || discount
                      ? FontWeight.w700
                      : FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return _section([
      _heading(
        l10n?.orderSummary ?? 'Order summary',
        Icons.receipt_long_outlined,
      ),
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
      Divider(height: 16, color: _border),
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: AppTheme.brandGold.withValues(alpha: 0.09),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: priceRow(
            l10n?.total ?? 'Total',
            formatCents(_total),
            bold: true,
          ),
        ),
      ),
      if (_credit > 0)
        priceRow(
          isDe ? 'Aus Ihrem Guthaben' : 'From your membership credit',
          '−${formatCents(_credit)}',
          discount: true,
        ),
      if (_voucherApplied > 0)
        priceRow(
          isDe ? 'Aus Ihren Gutscheinen' : 'From your vouchers',
          '−${formatCents(_voucherApplied)}',
          discount: true,
        ),
      if (_credit > 0 || _voucherApplied > 0)
        priceRow(
          isDe ? 'Noch zu zahlen' : 'Remaining to pay',
          formatCents(_toPay),
          bold: true,
        ),
      const SizedBox(height: 8),
      Text(
        l10n?.vatNotice ??
            'All prices include VAT. The VAT breakdown is shown on your order.',
        style: theme.textTheme.bodySmall?.copyWith(color: _muted),
      ),
    ]);
  }

  // ---------- body ----------

  double _checkoutInset(double width) =>
      ((width - 664) / 2).clamp(16.0, double.infinity);

  Widget _section(List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _goldOutline),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(
            alpha: AppTheme.isDark(context) ? 0.18 : 0.055,
          ),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _body(double width) {
    final l10n = AppLocalizations.of(context);
    final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return AppEmptyState(
        icon: Icons.wifi_off_rounded,
        title: l10n?.checkout ?? 'Checkout',
        message: _loadError!,
        actionLabel: l10n?.retry ?? 'Retry',
        onAction: _load,
      );
    }

    if (_items.isEmpty) {
      return AppEmptyState(
        icon: Icons.shopping_bag_outlined,
        title: l10n?.cartEmpty ?? 'Your cart is empty.',
        message:
            l10n?.cartEmptyMessage ?? 'Explore products to start your order.',
        actionLabel: l10n?.back ?? 'Back',
        onAction: () => Navigator.pop(context),
      );
    }

    final theme = Theme.of(context);

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.symmetric(
        horizontal: _checkoutInset(width),
        vertical: 12,
      ),
      children: [
        _section([
          _heading(
            isDe ? 'Ihre Bestellung' : 'Your order',
            Icons.shopping_bag_outlined,
          ),
          ...ListTile.divideTiles(tiles: _itemRows(), color: _goldOutline),
        ]),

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

        if (_requiresShipping) ...[
          _section(_deliverySection()),
          _section(_shippingMethodSection()),
        ],

        _section([
          _heading(
            l10n?.checkoutCreditPayment ?? 'Membership and Voucher Payment',
            Icons.workspace_premium_outlined,
          ),
          ..._paymentSection(),
          Divider(height: 18, color: _border),
          ..._voucherSection(),
        ]),
        _section(_paymentProviders()),
        _summary(),

        Material(
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: _goldOutline),
          ),
          clipBehavior: Clip.antiAlias,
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
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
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

  Widget? _bottomBar(double width) {
    if (_loading || _cart == null || _items.isEmpty) {
      return null;
    }

    final blocker = _blocker;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isDe = (l10n?.localeName ?? currentAppLocale).startsWith('de');
    final hasCreditApplied = _credit > 0 || _voucherApplied > 0;

    final colors = theme.colorScheme;
    final payable = Row(
      children: [
        Expanded(
          child: Text(
            hasCreditApplied
                ? (isDe ? 'Noch zu zahlen' : 'Remaining to pay')
                : (l10n?.total ?? 'Total'),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            formatCents(hasCreditApplied ? _toPay : _total),
            textAlign: TextAlign.end,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
    final action = FilledButton(
      onPressed: _canPlace ? _place : null,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.emeraldDark,
        foregroundColor: Colors.white,
        side: BorderSide(color: AppTheme.brandGold.withValues(alpha: 0.72)),
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: const StadiumBorder(),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      child: _placing
          ? SizedBox.square(
              dimension: 21,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.onSurfaceVariant,
              ),
            )
          : Text(_placeOrderText(context), textAlign: TextAlign.center),
    );
    return Material(
      color: colors.surface,
      elevation: 4,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: _goldOutline)),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: _checkoutInset(width),
            vertical: 10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (blocker != null && !_placing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    blocker,
                    style: theme.textTheme.bodySmall?.copyWith(color: _muted),
                  ),
                ),
              if (width >= 560)
                Row(
                  children: [
                    Expanded(child: payable),
                    const SizedBox(width: 24),
                    Expanded(child: action),
                  ],
                )
              else ...[
                payable,
                const SizedBox(height: 8),
                action,
              ],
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

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final checkboxTheme = theme.checkboxTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(color: colors.outlineVariant, width: 1.4);
        }
        return BorderSide(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.outline,
          width: 1.4,
        );
      }),
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (!states.contains(WidgetState.selected)) return Colors.transparent;
        return states.contains(WidgetState.disabled)
            ? colors.outline
            : colors.primary;
      }),
      checkColor: WidgetStatePropertyAll(colors.onPrimary),
    );

    // While the order is being sent, leaving would hide whether it worked.
    return PopScope(
      canPop: !_placing,
      child: LayoutBuilder(
        builder: (context, constraints) => Scaffold(
          backgroundColor: AppTheme.customerBackground(context),
          appBar: AppHeader(
            title: l10n?.checkout ?? 'Checkout',
            subtitle: isDe ? 'Sichere Kasse' : 'Secure Checkout',
            user: widget.user,
            showBackButton: !_placing,
          ),
          body: Theme(
            data: theme.copyWith(checkboxTheme: checkboxTheme),
            child: _body(constraints.maxWidth),
          ),
          bottomNavigationBar: _bottomBar(constraints.maxWidth),
        ),
      ),
    );
  }
}
