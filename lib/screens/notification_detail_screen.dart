import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../utils/money.dart';
import '../widgets/app_header.dart';

class NotificationDetailScreen extends StatelessWidget {
  const NotificationDetailScreen({
    super.key,
    required this.notification,
    required this.timestamp,
  });

  final Map<String, dynamic> notification;
  final String timestamp;

  String? _localized(Object? values, String language) {
    if (values is String) return values.trim().isEmpty ? null : values;
    if (values is! Map) return null;
    for (final code in [language, 'en', 'de', 'fallback']) {
      final value = values[code];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  String _money(int cents, String currency, String language) {
    if (currency == 'EUR') return formatCents(cents, language);
    return NumberFormat.currency(
      locale: language,
      name: currency,
      symbol: currency,
      decimalDigits: 2,
    ).format(cents / 100);
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final german = language == 'de';
    final details = notification['details'];
    final title = notification['title'] as String;
    final message = notification['message'] as String;
    return Scaffold(
      appBar: AppHeader(
        title: german ? 'Benachrichtigung' : 'Notification',
        showBackButton: true,
        showSettings: false,
        showProfile: false,
        showAdmin: false,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (timestamp.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    timestamp,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SelectableText(message, style: theme.textTheme.bodyLarge),
                if (details is Map && notification['type'] == 'order')
                  _order(context, details, language, german),
                if (details is Map && notification['type'] == 'discount')
                  _discount(details, language, german),
                if (details is Map &&
                    (notification['type'] == 'membership_purchase' ||
                        notification['type'] == 'voucher_purchase' ||
                        notification['type'] == 'membership_event' ||
                        notification['type'] == 'voucher_event'))
                  _purchase(context, details, language),
                if (details is Map && notification['type'] == 'refund')
                  _refund(context, details, language),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _purchase(BuildContext context, Map details, String language) {
    final l10n = AppLocalizations.of(context)!;
    final type = notification['type'];
    final membership =
        type == 'membership_purchase' || type == 'membership_event';
    final name = _localized(details['name'], language);
    DateTime? date(Object? value) {
      if (value is! String) return null;
      return DateTime.tryParse(
        value.endsWith('Z') ? value : '${value}Z',
      )?.toLocal();
    }

    final start = date(details['starts_at']);
    final expires = date(details['expires_at']);
    final purchased = date(details['purchased_at']);
    final eventDate = date(details['event_at']);
    final dates = DateFormat.yMMMMd(language);
    final currency = details['currency'];
    final paid = details['paid_cents'];
    final credit = details['credit_cents'];
    final discount = details['discount_percent'];
    final items = details['items'];
    return _DetailSection(
      heading: switch (type) {
        'membership_purchase' => l10n.notificationMembershipPurchase,
        'membership_event' => l10n.notificationMembership,
        'voucher_event' => l10n.notificationVoucher,
        _ => l10n.notificationVoucherPurchase,
      },
      children: [
        if (name != null)
          _DetailRow(
            membership
                ? l10n.notificationMembershipPlan
                : l10n.notificationVoucher,
            name,
          ),
        if (start != null)
          _DetailRow(l10n.notificationStartsOn, dates.format(start)),
        if (purchased != null)
          _DetailRow(l10n.notificationPurchaseDate, dates.format(purchased)),
        if (eventDate != null && eventDate != expires)
          _DetailRow(l10n.notificationEventDate, dates.format(eventDate)),
        if (expires != null) _DetailRow(l10n.validUntil, dates.format(expires)),
        if (discount is num)
          _DetailRow(
            l10n.notificationPlanDiscount,
            '${formatPercent(discount, language)}${language == 'de' ? ' ' : ''}%',
          ),
        if (credit is int && currency is String)
          _DetailRow(l10n.membershipCredit, _money(credit, currency, language)),
        if (items is List)
          for (final item in items.whereType<Map>()) ...[
            if (_localized(item['name'], language) case final String itemName)
              _DetailRow(
                itemName,
                item['quantity'] is int ? '× ${item['quantity']}' : '',
              ),
            if (item['value_cents'] is int && currency is String)
              _DetailRow(
                l10n.voucherValue,
                _money(item['value_cents'] as int, currency, language),
              ),
          ],
        if (paid is int && currency is String)
          _DetailRow(
            l10n.notificationPaidAmount,
            _money(paid, currency, language),
          ),
        if (details['value_cents'] case final int value when currency is String)
          _DetailRow(l10n.voucherValue, _money(value, currency, language)),
        if (details['used_cents'] case final int used when currency is String)
          _DetailRow(
            l10n.notificationVoucherUsed,
            _money(used, currency, language),
          ),
        if (details['payment_status'] == 'paid')
          _DetailRow(l10n.notificationPaymentStatus, l10n.notificationPaid),
      ],
    );
  }

  Widget _refund(BuildContext context, Map details, String language) {
    final l10n = AppLocalizations.of(context)!;
    final currency = details['currency'];
    return _DetailSection(
      heading: l10n.notificationRefund,
      children: [
        if (details['order_number'] case final String number)
          _DetailRow(l10n.orderNumber, number),
        if (details['refunded_cents'] case final int amount
            when currency is String)
          _DetailRow(
            l10n.notificationRefundAmount,
            _money(amount, currency, language),
          ),
      ],
    );
  }

  Widget _order(
    BuildContext context,
    Map details,
    String language,
    bool german,
  ) {
    final items = details['items'];
    final status = _localized(details['status'], language);
    final total = details['total_cents'];
    final currency = details['currency'];
    final tracking = details['tracking'];
    return _DetailSection(
      heading: german ? 'Bestelldetails' : 'Order details',
      children: [
        if (details['order_number'] case final String number)
          _DetailRow(german ? 'Bestellnummer' : 'Order number', number),
        if (status != null) _DetailRow('Status', status),
        if (items is List)
          for (final item in items.whereType<Map>())
            if ((_localized(item['names'], language) ?? item['name'])
                case final String name)
              _DetailRow(
                name,
                '× ${formatQuantity(num.tryParse('${item['quantity']}') ?? 0, language)}',
              ),
        if (total is int && currency is String)
          _DetailRow(
            german ? 'Gesamtbetrag' : 'Order total',
            _money(total, currency, language),
          ),
        if (tracking is List)
          for (final shipment in tracking.whereType<Map>())
            if (shipment['tracking_number'] case final String number)
              _DetailRow(
                _localized(shipment['carrier'], language) ??
                    AppLocalizations.of(context)!.notificationTracking,
                number,
              ),
      ],
    );
  }

  Widget _discount(Map details, String language, bool german) {
    final prices = details['prices'];
    final name = _localized(details['product_name'], language);
    final offer = _localized(details['offer'], language);
    final end = DateTime.tryParse('${details['ends_at']}')?.toLocal();
    return _DetailSection(
      heading: name ?? (german ? 'Angebot' : 'Offer'),
      children: [
        if (offer != null) _DetailRow(german ? 'Rabatt' : 'Discount', offer),
        if (prices is List && prices.isNotEmpty)
          for (final price in prices.whereType<Map>())
            if (price['original_cents'] is int &&
                price['discounted_cents'] is int &&
                price['currency'] is String) ...[
              _DetailRow(
                german ? 'Ursprünglicher Preis' : 'Original price',
                _money(
                  price['original_cents'] as int,
                  price['currency'] as String,
                  language,
                ),
              ),
              _DetailRow(
                german ? 'Angebotspreis' : 'Discounted price',
                _money(
                  price['discounted_cents'] as int,
                  price['currency'] as String,
                  language,
                ),
              ),
            ],
        _DetailRow(
          german ? 'Gültigkeit' : 'Availability',
          end == null
              ? (german ? 'Solange das Angebot gilt' : 'While the offer lasts')
              : DateFormat.yMMMd(language).add_jm().format(end),
        ),
      ],
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.heading, required this.children});

  final String heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      margin: const EdgeInsets.only(top: 24),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(heading, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0) const Divider(height: 1),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
