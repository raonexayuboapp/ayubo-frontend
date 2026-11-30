/// External payment methods exposed by checkout preview.
enum PaymentProvider {
  standard,
  paypal;

  static PaymentProvider fromOrder(Map<String, dynamic> order) =>
      order['payment_provider'] == 'paypal' ? paypal : standard;
}
