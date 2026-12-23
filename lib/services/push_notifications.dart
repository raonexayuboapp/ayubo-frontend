import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../screens/notification_screen.dart';
import '../firebase_options.dart';
import 'api_service.dart';
import 'snackbar_service.dart';

FirebaseOptions? get _firebaseOptions =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? DefaultFirebaseOptions.currentPlatform
        : null;

@pragma('vm:entry-point')
Future<void> firebaseBackgroundNotification(RemoteMessage message) async {
  // FCM displays the notification payload. The server already persisted the inbox row.
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: _firebaseOptions,
    );
  }
}

class PushNotifications with WidgetsBindingObserver {
  PushNotifications._() {
    WidgetsBinding.instance.addObserver(this);
  }

  static final instance = PushNotifications._();
  final navigatorKey = GlobalKey<NavigatorState>();
  final routes = RouteObserver<ModalRoute<dynamic>>();
  final updates = StreamController<void>.broadcast();
  static const _tray = MethodChannel('ayubo/notifications');
  static const _deviceKey = 'ayubo_push_installation';
  final _storage = const FlutterSecureStorage();
  Future<bool>? _setup;
  Future<void> _deviceOperation = Future.value();
  String? _registeredToken;
  Object? _userId;
  bool _opening = false;
  bool _registering = false;
  int _session = 0;
  Timer? _uploadRetry;
  int _retrySeconds = 30;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get canOpenAndroidNotificationSettings =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> openAndroidNotificationSettings() async {
    if (!canOpenAndroidNotificationSettings) return;
    try {
      await _tray.invokeMethod<bool>('notificationSettings');
    } on PlatformException {
      // System settings may be unavailable on some devices.
    } on MissingPluginException {
      // Older platform builds may not support this action.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _userId != null) {
      unawaited(register(_userId, refresh: true));
    }
  }

  Future<bool> _initialize() async {
    if (!_supported) return false;
    try {
      await Firebase.initializeApp(
        options: _firebaseOptions,
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        _tray.setMethodCallHandler((call) async {
          final id = int.tryParse('${call.arguments}');
          if (call.method != 'tap' || _userId == null || id == null || id < 1) {
            return false;
          }
          unawaited(_openId(id));
          return true;
        });
      }
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundNotification);
      FirebaseMessaging.onMessage.listen(
        (message) => unawaited(_foreground(message)),
      );
      FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => unawaited(_open(message)),
      );
      FirebaseMessaging.instance.onRegistered.listen(
        (token) => unawaited(_queueToken(token)),
        onError: (Object _) {},
      );
      return true;
    } catch (error) {
      debugPrint('Ayubo Firebase initialization failed: ${error.runtimeType}');
      return false;
    }
  }

  Future<void> register(Object? userId, {bool refresh = false}) async {
    if (userId == null ||
        _registering ||
        (!refresh && _userId == userId && _registeredToken != null)) {
      return;
    }
    final session = _session;
    _userId = userId;
    _registering = true;
    try {
      if (!await (_setup ??= _initialize())) {
        _setup = null;
        return;
      }
      if (session != _session) return;
      _userId = userId;
      final messaging = FirebaseMessaging.instance;
      try {
        final initial = await messaging.getInitialMessage();
        if (initial != null) unawaited(_open(initial));
        if (initial == null && defaultTargetPlatform == TargetPlatform.android) {
          final tapped = await _tray.invokeMethod<String>('takeTap');
          final id = int.tryParse(tapped ?? '');
          if (id != null && id > 0) unawaited(_openId(id));
        }
      } catch (error) {
        debugPrint('Ayubo notification tap recovery failed: ${error.runtimeType}');
      }
      var settings = await messaging.getNotificationSettings();
      const permissionKey = 'notification_permission_requested';
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional &&
          await _storage.read(key: permissionKey) == null) {
        await _storage.write(key: permissionKey, value: '1');
        settings = await messaging.requestPermission();
      }
      if (session != _session) return;
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        if (defaultTargetPlatform != TargetPlatform.iOS ||
            await messaging.getAPNSToken() != null) {
          await messaging.register();
        }
      }
    } catch (error) {
      debugPrint('Ayubo push registration failed: ${error.runtimeType}');
      // The notification centre is available when push is disabled or unavailable.
    } finally {
      _registering = false;
    }
  }

  Future<void> _queueToken(String token) {
    final user = _userId;
    _deviceOperation = _deviceOperation.then((_) async {
      if (user == null || user != _userId) return;
      try {
        final previous =
            _registeredToken ?? await _storage.read(key: _deviceKey);
        await ApiService.instance.notificationRequest(
          'POST',
          'notifications/device',
          body: {
            'token': token,
            'platform': defaultTargetPlatform == TargetPlatform.iOS
                ? 'ios'
                : 'android',
          },
        );
        _registeredToken = token;
        _uploadRetry?.cancel();
        _retrySeconds = 30;
        await _storage.write(key: _deviceKey, value: token);
        if (previous != null && previous != token) await _revoke(previous);
      } catch (error) {
        debugPrint('Ayubo device registration upload failed: ${error.runtimeType}');
        _uploadRetry?.cancel();
        if (user == _userId) {
          _uploadRetry = Timer(Duration(seconds: _retrySeconds), () {
            if (user == _userId) unawaited(_queueToken(token));
          });
          _retrySeconds = (_retrySeconds * 2).clamp(30, 300).toInt();
        }
      }
    });
    return _deviceOperation;
  }

  Future<void> unregister() async {
    _session++;
    _uploadRetry?.cancel();
    _retrySeconds = 30;
    _userId = null;
    await _deviceOperation;
    try {
      final token = _registeredToken ?? await _storage.read(key: _deviceKey);
      _registeredToken = null;
      await Future.wait<void>([
        if (token != null) _revoke(token),
        if (Firebase.apps.isNotEmpty && _supported)
          FirebaseMessaging.instance.unregister(),
      ]);
    } catch (_) {
      // Logout continues if push services are unavailable.
    } finally {
      try {
        await _storage.delete(key: _deviceKey);
      } catch (_) {
        // A storage error must not interrupt logout.
      }
    }
  }

  Future<void> _revoke(String token) async {
    await ApiService.instance.notificationRequest(
      'DELETE',
      'notifications/device',
      body: {'token': token},
    );
  }

  Future<void> _foreground(RemoteMessage message) async {
    if (_userId == null) return;
    updates.add(null);
    final notification = message.notification;
    final context = navigatorKey.currentContext;
    if (notification == null || context == null) return;
    final id = int.tryParse('${message.data['notification_id']}');
    if (id != null &&
        id > 0 &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        final shown = await _tray.invokeMethod<bool>('show', {
          'id': '$id',
          'title': notification.title ?? 'Ayubo Organics',
          'message': notification.body ?? '',
        });
        if (shown == true) return;
      } on PlatformException {
        // Fall back to the foreground banner.
      } on MissingPluginException {
        // An older platform build may lack the tray channel.
      }
    }
    if (!context.mounted) return;
    final german = Localizations.localeOf(context).languageCode == 'de';
    SnackbarService.showMessage(
      [notification.title, notification.body].whereType<String>().join('\n'),
      action: SnackBarAction(
        label: german ? 'Öffnen' : 'Open',
        onPressed: () => unawaited(_open(message)),
      ),
    );
  }

  Future<void> _open(RemoteMessage message) async {
    final id = int.tryParse('${message.data['notification_id']}');
    if (id != null && id > 0) await _openId(id);
  }

  Future<void> _openId(int id) async {
    if (_opening || _userId == null) return;
    _opening = true;
    try {
      final user = await ApiService.instance.me();
      final navigator = navigatorKey.currentState;
      if (navigator == null || _userId != user['id']) return;
      final route = navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              NotificationScreen(initialNotification: id, onUnread: (_) {}),
        ),
      );
      unawaited(route.then((_) => updates.add(null)));
    } catch (_) {
      // A push tap can outlive an authenticated session.
    } finally {
      _opening = false;
    }
  }
}
