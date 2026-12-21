import 'dart:async';

import 'package:ayubo_customer_app/l10n/app_localizations.dart';

import 'package:ayubo_customer_app/screens/admin_notifications_screen.dart';
import 'package:ayubo_customer_app/screens/notification_screen.dart';
import 'package:ayubo_customer_app/screens/notification_detail_screen.dart';
import 'package:ayubo_customer_app/widgets/notification_button.dart';
import 'package:ayubo_customer_app/services/push_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget home, {String language = 'en'}) => MaterialApp(
  locale: Locale(language),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: const [Locale('en'), Locale('de')],
  home: home,
);

Map<String, dynamic> item({bool german = false, bool read = false}) => {
  'id': 7,
  'title': german ? 'Bestellung versandt' : 'Order shipped',
  'message': german
      ? 'Ihre Bestellung ist unterwegs.'
      : 'Your order is on its way.',
  'type': 'order',
  'read_at': read ? '2026-12-01T12:00:00Z' : null,
  'created_at': '2026-12-01T12:00:00Z',
  'data': {'screen': 'order', 'id': 8},
};

void main() {
  testWidgets('voucher lifecycle details show the used amount in German', (tester) async {
    await tester.pumpWidget(app(
      const NotificationDetailScreen(
        timestamp: '',
        notification: {
          'type': 'voucher_event',
          'title': 'Geschenkgutschein eingelöst',
          'message': 'Dein Geschenkgutschein wurde für einen Einkauf verwendet.',
          'details': {
            'name': {'en': 'Gift voucher', 'de': 'Geschenkgutschein'},
            'currency': 'EUR',
            'value_cents': 2500,
            'used_cents': 1000,
            'event_at': '2026-12-07 13:00:00',
          },
        },
      ),
      language: 'de',
    ));
    await tester.pumpAndSettle();
    expect(find.text('Eingelöster Betrag'), findsOneWidget);
    expect(find.text('10,00 €'), findsOneWidget);
    expect(find.text('25,00 €'), findsOneWidget);
    expect(find.text('Gift voucher'), findsNothing);
  });
  testWidgets(
    'purchase details localize catalogue names and tolerate missing fields',
    (tester) async {
      const membership = NotificationDetailScreen(
        timestamp: '',
        notification: {
          'type': 'membership_purchase',
          'title': 'Mitgliedschaft aktiviert',
          'message': 'Deine Mitgliedschaft ist aktiv.',
          'details': {
            'name': {
              'en': 'Premium membership',
              'de': 'Premium-Mitgliedschaft',
            },
            'credit_cents': 2000,
            'starts_at': '2026-01-01 12:00:00',
            'expires_at': '2027-01-01 12:00:00',
            'paid_cents': 5000,
            'currency': 'EUR',
            'payment_status': 'paid',
          },
        },
      );
      await tester.pumpWidget(app(membership, language: 'de'));
      await tester.pumpAndSettle();
      expect(find.text('Premium-Mitgliedschaft'), findsOneWidget);
      expect(find.text('20,00 €'), findsOneWidget);
      expect(find.text('50,00 €'), findsOneWidget);
      expect(find.text('Erfolgreich'), findsOneWidget);
      expect(find.text('Laufzeit'), findsNothing);

      await tester.pumpWidget(
        app(
          const NotificationDetailScreen(
            timestamp: '',
            notification: {
              'type': 'voucher_purchase',
              'title': 'Gift voucher purchase complete',
              'message': 'Your gift voucher purchase was successful.',
              'details': {
                'currency': 'EUR',
                'paid_cents': 5000,
                'items': [
                  {
                    'name': {'en': 'Gift voucher', 'de': 'Geschenkgutschein'},
                    'value_cents': 2500,
                    'quantity': 2,
                  },
                  {
                    'name': {'en': '', 'de': 'Nur Deutsch'},
                  },
                ],
              },
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gift voucher'), findsOneWidget);
      expect(find.text('Geschenkgutschein'), findsNothing);
      expect(find.text('Nur Deutsch'), findsOneWidget);
      expect(find.text('€25.00'), findsOneWidget);
      expect(find.text('× 2'), findsOneWidget);
    },
  );
  testWidgets('the admin composer follows German and English app locales', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final screen = AdminNotificationsScreen(
      request: (method, path, {body}) async => {'items': []},
    );
    await tester.pumpWidget(app(screen, language: 'de'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Neue Benachrichtigung'));
    await tester.pumpAndSettle();
    expect(find.text('Empfänger'), findsOneWidget);
    expect(find.text('Alle Kunden'), findsOneWidget);
    final field = find.widgetWithText(
      TextFormField,
      'Benachrichtigungstitel (Englisch)',
    );
    await tester.enterText(field, 'Original English title');
    expect(find.text('Benachrichtigungstext (Deutsch)'), findsOneWidget);
    await tester.tap(find.text('Vorschau und Versand'));
    await tester.pumpAndSettle();
    expect(find.text('Pflichtfeld'), findsWidgets);

    await tester.pumpWidget(app(screen));
    await tester.pumpAndSettle();
    expect(find.text('English title'), findsOneWidget);
    expect(find.text('German title'), findsOneWidget);
    expect(find.text('Original English title'), findsOneWidget);
    expect(find.text('Benachrichtigungstitel (Englisch)'), findsNothing);
  });
  testWidgets('order detail displays all saved lines and German amounts', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const NotificationDetailScreen(
          timestamp: '4. Dez. 2026',
          notification: {
            'type': 'order',
            'title': 'Bestellung versandt',
            'message': 'Ihre Bestellung ist unterwegs.',
            'details': {
              'order_number': 'AYB-1024',
              'status': {'en': 'Shipped', 'de': 'Versandt'},
              'total_cents': 3450,
              'currency': 'EUR',
              'items': [
                {'name': 'Bio-Kokosöl', 'quantity': '2.000'},
                {'name': 'Kräutertee', 'quantity': '1.500'},
              ],
            },
          },
        ),
        language: 'de',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AYB-1024'), findsOneWidget);
    expect(find.text('Versandt'), findsOneWidget);
    expect(find.text('Bio-Kokosöl'), findsOneWidget);
    expect(find.text('Kräutertee'), findsOneWidget);
    expect(find.text('× 2'), findsOneWidget);
    expect(find.text('× 1,5'), findsOneWidget);
    expect(find.text('34,50 €'), findsOneWidget);
  });

  testWidgets('offer detail displays the snapshot prices and validity', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const NotificationDetailScreen(
          timestamp: 'Dec 4, 2026',
          notification: {
            'type': 'discount',
            'title': 'Offer available',
            'message': 'Try our herbal tea.',
            'details': {
              'product_name': {'en': 'Herbal Tea'},
              'offer': {'en': '20% off'},
              'prices': [
                {
                  'original_cents': 1500,
                  'discounted_cents': 1200,
                  'currency': 'EUR',
                },
              ],
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Herbal Tea'), findsOneWidget);
    expect(find.text('20% off'), findsOneWidget);
    expect(find.text('€15.00'), findsOneWidget);
    expect(find.text('€12.00'), findsOneWidget);
    expect(find.text('While the offer lasts'), findsOneWidget);
  });

  testWidgets('a read failure still opens the full notification', (
    tester,
  ) async {
    final notice = item();
    await tester.pumpWidget(
      app(
        NotificationScreen(
          onUnread: (_) {},
          request: (method, path, {body}) async {
            if (method == 'POST') throw StateError('Read request failed');
            return {
              'items': [notice],
              'unread': 1,
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(notice['title'] as String));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationDetailScreen), findsOneWidget);
    expect(find.text(notice['message'] as String), findsWidgets);
    expect(notice['read_at'], isNull);
  });
  setUp(
    () => FlutterSecureStorage.setMockInitialValues({'auth_token': 'fixture'}),
  );

  testWidgets('viewing the inbox clears only the badge until a new notice', (tester) async {
    var badge = 1;
    final requests = <String>[];
    await tester.pumpWidget(app(Scaffold(appBar: AppBar(actions: [
      NotificationButton(user: const {'id': 1}, request: (method, path, {body}) async {
        requests.add('$method $path');
        if (path == 'notifications/unread') return {'unread': 1, 'badge': badge};
        if (path == 'notifications/acknowledge') {
          badge = 0;
          return {'badge': badge};
        }
        return {'items': [item()], 'unread': 1};
      }),
    ]))));
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(requests, contains('POST notifications/acknowledge'));
    expect(find.byTooltip('Mark as read'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    expect(requests.where((r) => r.endsWith('/read') || r.endsWith('/read-all')), isEmpty);
    badge = 1;
    PushNotifications.instance.updates.add(null);
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'shows loading, reloads translations and retains items on error',
    (tester) async {
      final initial = Completer<Map<String, dynamic>>();
      var german = false;
      var fail = false;
      var calls = 0;
      final screen = NotificationScreen(
        onUnread: (_) {},
        request: (method, path, {body}) async {
          if (++calls == 1) return initial.future;
          if (fail) throw StateError('offline');
          return {
            'items': [item(german: german)],
            'unread': 1,
          };
        },
      );

      await tester.pumpWidget(app(screen));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      initial.complete({
        'items': [item()],
        'unread': 1,
      });
      await tester.pumpAndSettle();
      expect(find.text('Order shipped'), findsOneWidget);

      german = true;
      await tester.pumpWidget(app(screen, language: 'de'));
      await tester.pumpAndSettle();
      expect(find.text('Order shipped'), findsNothing);
      expect(find.text('Bestellung versandt'), findsOneWidget);

      fail = true;
      final refresh = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      await refresh.onRefresh();
      await tester.pumpAndSettle();
      expect(find.text('Bestellung versandt'), findsOneWidget);
      expect(
        find.text('Laden fehlgeschlagen. Erneut versuchen'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'updates the bell after marking read and displays the unread empty state',
    (tester) async {
      var unread = 100;
      var badgeCount = 100;
      final requests = <String>[];
      await tester.pumpWidget(
        app(
          Scaffold(
            appBar: AppBar(
              actions: [
                NotificationButton(
                  user: const {'id': 1},
                  request: (method, path, {body}) async {
                    requests.add(path);
                    if (path == 'notifications/unread') {
                      return {'unread': unread, 'badge': badgeCount};
                    }
                    if (path == 'notifications/acknowledge') {
                      badgeCount = 0;
                      return {'badge': badgeCount};
                    }
                    if (path.endsWith('/read')) unread = 99;
                    if (path.endsWith('/read-all')) unread = 0;
                    if (method == 'POST') return {'unread': unread};
                    return {
                      'items': unread < 100 && path.endsWith('=1')
                          ? []
                          : [item(read: unread < 100)],
                      'unread': unread,
                    };
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('99+'), findsOneWidget);
      final bell = tester.getCenter(find.byIcon(Icons.notifications_outlined));
      final settings = tester.getCenter(find.byIcon(Icons.settings_outlined));
      expect(settings.dx - bell.dx, lessThanOrEqualTo(50));
      expect(settings.dx, greaterThan(bell.dx));

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(requests, contains('notifications/acknowledge'));
      expect(unread, 100);
      expect(
        tester.widget<Text>(find.text('Order shipped')).style?.fontWeight,
        FontWeight.w700,
      );
      await tester.tap(find.byTooltip('Mark as read'));
      await tester.pumpAndSettle();
      expect(requests, contains('notifications/7/read'));
      expect(
        tester.widget<Text>(find.text('Order shipped')).style?.fontWeight,
        FontWeight.w400,
      );

      await tester.tap(find.text('Order shipped'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationDetailScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mark all as read'));
      await tester.pumpAndSettle();
      expect(requests, contains('notifications/read-all'));

      await tester.tap(find.text('Unread'));
      await tester.pumpAndSettle();
      expect(find.text('No notifications'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final badge = tester.widget<Badge>(
        find.descendant(
          of: find.byTooltip('Notifications'),
          matching: find.byType(Badge),
        ),
      );
      expect(badge.isLabelVisible, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'admin validates translations, debounces search and confirms multiple recipients',
    (tester) async {
      tester.view.physicalSize = const Size(850, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = <String>[];
      Map<String, dynamic>? draft;
      await tester.pumpWidget(
        app(
          AdminNotificationsScreen(
            request: (method, path, {body}) async {
              calls.add('$method $path');
              if (path.contains('customers?')) {
                final more = path.contains('page=2');
                return {
                  'next_page': more ? null : 2,
                  'items': [
                    if (!more)
                      {
                        'id': 5,
                        'first_name': 'Anna',
                        'last_name': 'Smith',
                        'email': 'anna@example.com',
                      },
                    if (more)
                      {
                        'id': 8,
                        'first_name': 'Ben',
                        'last_name': 'Smith',
                        'email': 'ben@example.com',
                      },
                  ],
                };
              }
              if (method == 'POST') {
                if (body != null) draft = body as Map<String, dynamic>;
                return {'id': 3};
              }
              return {'items': []};
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('New notification'));
      await tester.pumpAndSettle();
      final review = find.text('Review and send');
      await tester.scrollUntilVisible(
        review,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsWidgets);

      final audience = find.text('All customers');
      await tester.scrollUntilVisible(
        audience,
        -140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(audience);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Specific customers').last);
      await tester.pumpAndSettle();
      final search = find.widgetWithText(TextField, 'Search by name or email');
      await tester.enterText(search, 'S');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(search, 'Smith');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.contains('customers?')), hasLength(1));
      await tester.tap(find.text('Anna Smith'));
      await tester.tap(find.text('More customers'));
      await tester.pumpAndSettle();
      expect(calls.last, contains('page=2'));
      await tester.tap(find.text('Ben Smith'));

      for (final label in [
        'English title',
        'English message',
        'German title',
        'German message',
      ]) {
        final field = find.widgetWithText(TextFormField, label);
        await tester.scrollUntilVisible(
          field,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(field, 'Test $label');
      }
      await tester.scrollUntilVisible(
        review,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(find.text('Send notification?'), findsOneWidget);
      expect(find.textContaining('2 selected customers'), findsWidgets);
      expect(draft, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(draft?['recipients'], [5, 8]);
      expect(calls, contains('POST admin/notifications/3/send'));
    },
  );

  testWidgets('admin edits and deletes a draft from the drafts view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(850, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? draft = {
      'title': {'en': 'Draft to edit', 'de': 'Entwurf'},
      'message': {'en': '', 'de': ''},
      'audience': 'all',
      'recipients': <int>[],
      'data': {'screen': 'home'},
    };

    await tester.pumpWidget(
      app(
        AdminNotificationsScreen(
          request: (method, path, {body}) async {
            if (method == 'PATCH') {
              expect(path, 'admin/notifications/4');
              draft = body as Map<String, dynamic>;
              return {'id': 4};
            }
            if (method == 'DELETE') {
              expect(path, 'admin/notifications/4');
              draft = null;
              return {'id': 4};
            }
            return {
              'items': [
                if (draft != null)
                  {'id': 4, 'status': 'draft', 'payload': draft},
              ],
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Draft to edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'English title'),
      'Edited draft',
    );
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    expect(find.text('Edited draft'), findsOneWidget);

    await tester.tap(find.text('Edited draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No notification drafts'), findsOneWidget);

    await tester.tap(find.text('Send history'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications sent'), findsOneWidget);
  });

  testWidgets('push entry opens the complete message and marks it read', (
    tester,
  ) async {
    final requests = <String>[];
    const message =
        'This is the complete message from a notification whose older payload links to an order.';
    final unreadItem = {...item(), 'message': message};
    final badgeCounts = <int>[];
    await tester.pumpWidget(
      app(
        NotificationScreen(
          initialNotification: 7,
          onUnread: badgeCounts.add,
          request: (method, path, {body}) async {
            requests.add('$method $path');
            if (path == 'notifications/7') return unreadItem;
            if (path == 'notifications/acknowledge') return {'badge': 0};
            if (method == 'POST') return {'unread': 0};
            return {
              'items': [unreadItem],
              'unread': requests.contains('POST notifications/7/read') ? 0 : 1,
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NotificationDetailScreen), findsOneWidget);
    expect(find.widgetWithText(SelectableText, message), findsOneWidget);
    expect(
      requests,
      containsAllInOrder(['GET notifications/7', 'POST notifications/7/read']),
    );
    expect(badgeCounts.last, 0);
  });
}
