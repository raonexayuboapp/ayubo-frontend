import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef PaymentRecord = Map<String, dynamic>;

/// The backend owns the provider reference and the capture decision.
class PayPalPayment {
  const PayPalPayment._(this.id, this.approvalUrl, this.readyToConfirm);

  static const actionType = 'paypal_approval';
  static const _storage = FlutterSecureStorage();
  static const _hosts = {
    'paypal.com',
    'www.paypal.com',
    'sandbox.paypal.com',
    'www.sandbox.paypal.com',
  };

  final int id;
  final Uri? approvalUrl;
  final bool readyToConfirm;

  static PayPalPayment? fromResponse(PaymentRecord data) {
    final payment = data['payment'];
    final action = data['action'];
    if (payment is! Map || action is! Map || action['type'] != actionType) {
      return null;
    }
    final id = payment['id'];
    if (id is! int ||
        id <= 0 ||
        action['capture_path'] != '/api/payments/$id/paypal/capture') {
      return null;
    }
    final url = approvalUri(action['approval_url']);
    final status = action['provider_status'];
    return PayPalPayment._(
      id,
      url,
      status == 'APPROVED' || status == 'COMPLETED',
    );
  }

  static Uri? approvalUri(Object? value) {
    if (value is! String ||
        value.isEmpty ||
        value.contains(RegExp(r'[\s\\]'))) {
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        !_hosts.contains(uri.host) ||
        uri.authority.contains('@') ||
        uri.port != 443) {
      return null;
    }
    return uri;
  }

  static String scope(String apiBase, Object? userId, int orderId) =>
      '${apiBase}_${userId}_$orderId';

  static String _key(String scope) => 'paypal_pending_capture_$scope';

  static Future<PayPalPayment?> recover(String scope) async {
    final id = int.tryParse(await _storage.read(key: _key(scope)) ?? '');
    return id == null || id <= 0 ? null : PayPalPayment._(id, null, true);
  }

  Future<void> remember(String scope) =>
      _storage.write(key: _key(scope), value: id.toString());

  static Future<void> forget(String scope) => _storage.delete(key: _key(scope));

  Future<PaymentRecord?> confirm({
    required int orderId,
    required Future<void> Function(int) capture,
    required Future<PaymentRecord> Function(int) refresh,
  }) async {
    try {
      await capture(id);
    } on Exception {
      // The server may have recorded payment before a response was lost.
    }
    final order = await refresh(orderId);
    return order['id'] == orderId && order['payment_status'] == 'paid'
        ? order
        : null;
  }
}
