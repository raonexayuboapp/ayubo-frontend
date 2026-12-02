import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/paypal_payment.dart';
import '../services/payment_provider.dart';
import '../services/snackbar_service.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import '../utils/receipt_download.dart';
import '../widgets/app_header.dart';

typedef PaymentData = Map<String, dynamic>;

/// Pays an unpaid order. It starts the payment and shows what the server says to do next.
/// Pops with the updated order when the payment worked, or with nothing when the customer leaves.
class PaymentScreen extends StatefulWidget {
  final Map<String, dynamic> order;
  final Map<String, dynamic> user;
  final PaymentData? initialPayment;
  PaymentProvider get paymentProvider => PaymentProvider.fromOrder(order);
  final ApiService? api;
  const PaymentScreen({
    super.key,
    required this.order,
    required this.user,
    this.initialPayment,
    this.api,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  PaymentData? _data; // {payment, action}
  Map<String, dynamic>? _paidOrder;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  PayPalPayment? _paypal;
  bool _approvalOpened = false;
  bool _providerMismatch = false;

  bool get _providerUnavailable => _providerMismatch;

  ApiService get _api => widget.api ?? ApiService.instance;
  int get _orderId => (widget.order['id'] as num).toInt();
  String get _captureScope =>
      PayPalPayment.scope(ApiService.baseUrl, widget.user['id'], _orderId);

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPayment;
    if (initial == null) {
      _start();
    } else {
      _data = initial;
      _paypal = PayPalPayment.fromResponse(initial);
      _loading = false;
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.payOrder(_orderId);
      if (!mounted) return;

      // Check if backend processed immediate payment (e.g. DevGateway simulation or 0-cost payment)
      final action = data['action'] as PaymentData?;
      final payment = data['payment'] as PaymentData?;
      final provider = widget.order['payment_provider'];
      final isPaid =
          action?['type'] == 'paid' || payment?['status'] == 'succeeded';
      if (!isPaid &&
          provider != null &&
          (payment?['provider'] != provider ||
              (provider == 'paypal' &&
                  action?['type'] != PayPalPayment.actionType))) {
        setState(() {
          _loading = false;
          _providerMismatch = true;
        });
        return;
      }

      if (isPaid) {
        Map<String, dynamic>? resolvedOrder =
            data['order'] as Map<String, dynamic>?;
        if (resolvedOrder == null) {
          try {
            resolvedOrder = await _api.getOrder(widget.order['id'] as int);
          } catch (_) {}
        }
        if (!mounted) return;
        setState(() {
          _data = data;
          _paidOrder = resolvedOrder ?? widget.order;
          _loading = false;
        });
        return;
      }

      setState(() {
        _data = data;
        _paypal = PayPalPayment.fromResponse(data);
        _approvalOpened = false;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;

      if (e.statusCode == 409 &&
          e.message.toLowerCase().contains('already being processed')) {
        try {
          final pending = await PayPalPayment.recover(_captureScope);
          if (!mounted) return;
          if (pending != null) {
            setState(() {
              _paypal = pending;
              _loading = false;
            });
            return;
          }
        } on Exception {
          // Show the original API error below.
        }
      }

      // If the order is already paid, fetch the latest order state and show success
      if (e.statusCode == 409 &&
          e.message.toLowerCase().contains('already paid')) {
        try {
          final updated = await _api.getOrder(widget.order['id'] as int);
          if (!mounted) return;
          setState(() {
            _paidOrder = updated;
            _loading = false;
          });
          return;
        } catch (_) {}
      }

      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unable to connect to payment gateway. Please try again.';
      });
    }
  }

  /// Development payment flow trigger
  Future<void> _dev(String pathKey, {required bool succeeds}) async {
    if (_busy) return;
    final action = _data!['action'] as PaymentData;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final order = await _api.devPayment(action[pathKey] as String);
      if (!mounted) return;

      if (succeeds) {
        setState(() {
          _busy = false;
          _paidOrder = order;
        });
        return;
      }
      setState(() => _busy = false);
      SnackbarService.showMessage(
        'The payment failed. You can try again.',
        context: context,
      );
      await _start();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Future<void> _openPayPal(Uri url) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      setState(() {
        if (opened) {
          _approvalOpened = true;
        } else {
          _error = AppLocalizations.of(context)?.paypalOpenFailed;
        }
      });
    } on Exception {
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context)?.paypalOpenFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmPayPal(PayPalPayment paypal) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await paypal.remember(_captureScope);
      final order = await paypal.confirm(
        orderId: _orderId,
        capture: _api.capturePayPal,
        refresh: _api.getOrder,
      );
      if (!mounted) return;
      if (order == null) {
        setState(
          () => _error = AppLocalizations.of(context)?.paypalNotConfirmed,
        );
      } else {
        setState(() => _paidOrder = order);
        try {
          await PayPalPayment.forget(_captureScope);
        } on Exception {
          // The verified order is already paid.
        }
      }
    } on Exception {
      if (mounted) {
        setState(
          () => _error = AppLocalizations.of(context)?.paypalNotConfirmed,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _paypalActions() {
    final l10n = AppLocalizations.of(context)!;
    final paypal = _paypal;
    final approvalUrl = paypal?.approvalUrl;
    final canConfirm =
        paypal != null && (paypal.readyToConfirm || _approvalOpened);
    if (approvalUrl == null && !canConfirm) {
      return [
        Text(l10n.paypalApprovalUnavailable),
        TextButton(onPressed: _busy ? null : _start, child: Text(l10n.retry)),
      ];
    }
    return [
      Text(l10n.paypalInstructions),
      const SizedBox(height: 12),
      if (approvalUrl != null)
        FilledButton(
          onPressed: _busy ? null : () => _openPayPal(approvalUrl),
          child: Text(l10n.paypalOpen),
        ),
      OutlinedButton(
        onPressed: _busy || !canConfirm ? null : () => _confirmPayPal(paypal),
        child: Text(l10n.paypalConfirm),
      ),
      if (_busy) const LinearProgressIndicator(),
    ];
  }

  Widget _successView() {
    final theme = Theme.of(context);
    final goldColor = theme.colorScheme.secondary;
    final order = _paidOrder ?? widget.order;
    final orderNumber = (order['number'] as String?) ?? '${order['id']}';
    final orderId = (order['id'] as num).toInt();
    final total =
        ((order['totals'] as Map<String, dynamic>?)?['total_cents'] as num?)
            ?.toInt() ??
        ((widget.order['totals'] as Map<String, dynamic>?)?['total_cents']
                as num?)
            ?.toInt() ??
        0;

    return Center(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.green.shade600.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle_outline_rounded,
                size: 64,
                color: Colors.green.shade600,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Payment Successful!',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Order $orderNumber',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatCents(total),
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: goldColor,
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Your payment has been received and confirmed. You can view your order status or download the official receipt below.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () => downloadReceipt(context, orderId, orderNumber),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: goldColor,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.download_outlined, size: 20),
            label: const Text(
              'Download Receipt (PDF)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, _paidOrder),
            style: OutlinedButton.styleFrom(
              foregroundColor: goldColor,
              side: BorderSide(color: goldColor),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'View Order Details',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    final theme = Theme.of(context);
    final goldColor = theme.colorScheme.secondary;

    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: goldColor, strokeWidth: 2),
      );
    }

    if (_providerUnavailable) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppLocalizations.of(context)?.checkoutPayPalUnavailable ??
                'PayPal is unavailable on this shop. Check the order in My Orders.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_data == null && _paypal != null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Order ${widget.order['number']}'),
          const SizedBox(height: 16),
          ..._paypalActions(),
          if (_error != null) Text(_error!),
        ],
      );
    }

    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 40,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Try again'),
                style: TextButton.styleFrom(foregroundColor: goldColor),
              ),
            ],
          ),
        ),
      );
    }

    final payment = _data!['payment'] as PaymentData;
    final action = _data!['action'] as PaymentData;
    final amount = (payment['amount_cents'] as num).toInt();
    final orderTotal =
        ((widget.order['totals'] as Map<String, dynamic>)['total_cents'] as num)
            .toInt();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Order ${widget.order['number']}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          formatCents(amount),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: goldColor,
          ),
        ),
        if (amount < orderTotal)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${formatCents(orderTotal - amount)} has already been applied to your order.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        const SizedBox(height: 24),
        if (action['type'] == 'dev_confirm') ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.3,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: goldColor.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.developer_mode, color: goldColor, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Development mode sandbox. No real transaction takes place.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () => _dev('confirm_path', succeeds: true),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: goldColor,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _busy
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: goldColor,
                    ),
                  )
                : Text(
                    'Pay ${formatCents(amount)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _busy ? null : () => _dev('fail_path', succeeds: false),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(
                color: theme.colorScheme.error.withValues(alpha: 0.5),
              ),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Simulate a failed payment'),
          ),
        ] else if (action['type'] == PayPalPayment.actionType)
          ..._paypalActions()
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'This payment gateway mode is not supported in the mobile client yet. Please try again after updating.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
            ),
          ),
        const SizedBox(height: 24),
        Text(
          'Your items stay reserved for a short time. If you leave now, you can complete the payment later from My Orders.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) {
          Navigator.pop(context, _paidOrder);
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.customerBackground(context),
        appBar: AppHeader(
          title: _paidOrder != null ? 'Payment Succeeded' : 'Payment',
          subtitle: 'Order #${widget.order['id']}',
          user: widget.user,
          showBackButton: !_busy,
          onBack: () => Navigator.pop(context, _paidOrder),
        ),
        body: _paidOrder != null ? _successView() : _content(),
      ),
    );
  }
}
