import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
    if (values is! Map) return null;
    for (final code in [language, 'en', 'de']) {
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
                  _order(details, language, german),
                if (details is Map && notification['type'] == 'discount')
                  _discount(details, language, german),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _order(Map details, String language, bool german) {
    final items = details['items'];
    final status = _localized(details['status'], language);
    final total = details['total_cents'];
    final currency = details['currency'];
    return _DetailSection(
      heading: german ? 'Bestelldetails' : 'Order details',
      children: [
        if (details['order_number'] case final String number)
          _DetailRow(german ? 'Bestellnummer' : 'Order number', number),
        if (status != null) _DetailRow('Status', status),
        if (items is List)
          for (final item in items.whereType<Map>())
            if (item['name'] case final String name)
              _DetailRow(
                name,
                '× ${formatQuantity(num.tryParse('${item['quantity']}') ?? 0, language)}',
              ),
        if (total is int && currency is String)
          _DetailRow(
            german ? 'Gesamtbetrag' : 'Order total',
            _money(total, currency, language),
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
