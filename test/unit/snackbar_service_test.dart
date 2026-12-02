import 'package:ayubo_customer_app/services/snackbar_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _buildTestApp({
  required Widget home,
  bool accessibleNavigation = false,
}) {
  return MaterialApp(
    scaffoldMessengerKey: SnackbarService.messengerKey,
    navigatorObservers: [SnackbarNavigatorObserver()],
    builder: (context, child) {
      if (!accessibleNavigation) return child!;
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
        child: child!,
      );
    },
    home: home,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    SnackbarService.dismissAll();
  });

  group('SnackbarService automatic dismissal', () {
    testWidgets('dismisses snackbar automatically after configured duration', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => SnackbarService.show(
                  const SnackBar(
                    content: Text('Item added'),
                    duration: Duration(seconds: 2),
                  ),
                ),
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.text('Item added'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('Item added'), findsNothing);
    });

    testWidgets(
      'dismisses snackbar with action even when accessibleNavigation is true',
      (tester) async {
        await tester.pumpWidget(
          _buildTestApp(
            accessibleNavigation: true,
            home: Scaffold(
              body: ElevatedButton(
                onPressed: () => SnackbarService.show(
                  SnackBar(
                    content: const Text('Added to cart'),
                    duration: const Duration(seconds: 3),
                    action: SnackBarAction(
                      label: 'View Cart',
                      onPressed: () {},
                    ),
                  ),
                ),
                child: const Text('Show'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Show'));
        await tester.pump();
        expect(find.text('Added to cart'), findsOneWidget);
        expect(find.text('View Cart'), findsOneWidget);

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        expect(find.text('Added to cart'), findsNothing);
      },
    );
  });

  group('SnackbarService replacement and no queuing', () {
    testWidgets('replaces visible snackbar immediately and never replays old', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestApp(
          home: Scaffold(
            body: Column(
              children: [
                ElevatedButton(
                  onPressed: () => SnackbarService.show(
                    const SnackBar(
                      content: Text('First message'),
                      duration: Duration(seconds: 4),
                    ),
                  ),
                  child: const Text('First'),
                ),
                ElevatedButton(
                  onPressed: () => SnackbarService.show(
                    const SnackBar(
                      content: Text('Second message'),
                      duration: Duration(seconds: 2),
                    ),
                  ),
                  child: const Text('Second'),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('First'));
      await tester.pump();
      expect(find.text('First message'), findsOneWidget);

      await tester.tap(find.text('Second'));
      await tester.pump();

      expect(find.text('First message'), findsNothing);
      expect(find.text('Second message'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('First message'), findsNothing);
      expect(find.text('Second message'), findsNothing);
    });
  });

  group('SnackbarService navigation dismissal', () {
    testWidgets('dismisses snackbar on push, pushReplacement, pop, popUntil', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => SnackbarService.show(
                      const SnackBar(
                        content: Text('Active notice'),
                        duration: Duration(seconds: 10),
                      ),
                    ),
                    child: const Text('Show'),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (ctx2) => Scaffold(
                          body: Column(
                            children: [
                              ElevatedButton(
                                onPressed: () => SnackbarService.show(
                                  const SnackBar(
                                    content: Text('Second screen notice'),
                                    duration: Duration(seconds: 10),
                                  ),
                                ),
                                child: const Text('Show2'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx2),
                                child: const Text('Pop'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pushReplacement(
                                  ctx2,
                                  MaterialPageRoute(
                                    builder: (ctx3) => Scaffold(
                                      body: Column(
                                        children: [
                                          ElevatedButton(
                                            onPressed: () =>
                                                SnackbarService.show(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Third screen notice',
                                                    ),
                                                    duration: Duration(
                                                      seconds: 10,
                                                    ),
                                                  ),
                                                ),
                                            child: const Text('Show3'),
                                          ),
                                          ElevatedButton(
                                            onPressed: () => Navigator.popUntil(
                                              ctx3,
                                              (r) => r.isFirst,
                                            ),
                                            child: const Text('PopUntil'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                child: const Text('Replace'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    child: const Text('Push'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. Push dismisses snackbar
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.text('Active notice'), findsOneWidget);

      await tester.tap(find.text('Push'));
      await tester.pumpAndSettle();
      expect(find.text('Active notice'), findsNothing);

      // 2. pushReplacement dismisses snackbar
      await tester.tap(find.text('Show2'));
      await tester.pump();
      expect(find.text('Second screen notice'), findsOneWidget);

      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      expect(find.text('Second screen notice'), findsNothing);

      // 3. popUntil dismisses snackbar
      await tester.tap(find.text('Show3'));
      await tester.pump();
      expect(find.text('Third screen notice'), findsOneWidget);

      await tester.tap(find.text('PopUntil'));
      await tester.pumpAndSettle();
      expect(find.text('Third screen notice'), findsNothing);

      // 4. pop dismisses snackbar
      await tester.tap(find.text('Push'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show2'));
      await tester.pump();
      expect(find.text('Second screen notice'), findsOneWidget);

      await tester.tap(find.text('Pop'));
      await tester.pumpAndSettle();
      expect(find.text('Second screen notice'), findsNothing);
    });

    testWidgets('snackbar action callback still fires when tapped', (
      tester,
    ) async {
      var actionTapped = false;

      await tester.pumpWidget(
        _buildTestApp(
          home: Scaffold(
            body: ElevatedButton(
              onPressed: () => SnackbarService.show(
                SnackBar(
                  content: const Text('Added'),
                  duration: const Duration(seconds: 4),
                  action: SnackBarAction(
                    label: 'View Cart',
                    onPressed: () {
                      actionTapped = true;
                    },
                  ),
                ),
              ),
              child: const Text('Show'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('View Cart'));
      await tester.pump();

      expect(actionTapped, isTrue);
    });
  });
}
