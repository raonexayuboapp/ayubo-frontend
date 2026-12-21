import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/notification_screen.dart';
import '../services/api_service.dart';
import '../services/push_notifications.dart';
import '../theme/app_theme.dart';

class NotificationButton extends StatefulWidget {
  const NotificationButton({super.key, this.user, this.color, this.request});

  final Map<String, dynamic>? user;
  final Color? color;
  final NotificationRequest? request;

  @override
  State<NotificationButton> createState() => _NotificationButtonState();
}

class _NotificationButtonState extends State<NotificationButton>
    with WidgetsBindingObserver, RouteAware {
  int _unread = 0;
  int _request = 0;
  bool _signedIn = false;
  Timer? _poll;
  StreamSubscription<void>? _push;
  ModalRoute<dynamic>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      PushNotifications.instance.routes.unsubscribe(this);
      _route = route;
      if (route != null) PushNotifications.instance.routes.subscribe(this, route);
    }
  }

  @override
  void didPopNext() => _refresh();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _push = PushNotifications.instance.updates.stream.listen((_) => _refresh());
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void didUpdateWidget(covariant NotificationButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?['id'] != widget.user?['id']) {
      _unread = 0;
      _refresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(PushNotifications.instance.register(widget.user?['id'], refresh: true));
      _refresh();
    }
  }

  @override
  void dispose() {
    PushNotifications.instance.routes.unsubscribe(this);
    _poll?.cancel();
    _push?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final request = ++_request;
    try {
      final signedIn = await ApiService.instance.hasToken();
      if (!mounted || request != _request) return;
      setState(() {
        _signedIn = signedIn;
        if (!signedIn) _unread = 0;
      });
      if (!signedIn) return;
      unawaited(PushNotifications.instance.register(widget.user?['id']));
      final result =
          await (widget.request ?? ApiService.instance.notificationRequest)(
            'GET',
            'notifications/unread',
          );
      if (mounted && request == _request) {
        _setUnread((result['badge'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {
      // Keep the last known count during a connection failure.
    }
  }

  void _setUnread(int count) {
    if (!mounted) return;
    _request++;
    setState(() => _unread = count < 0 ? 0 : count);
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            NotificationScreen(onUnread: _setUnread, request: widget.request),
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) return const SizedBox.shrink();
    final german = Localizations.localeOf(context).languageCode == 'de';
    return IconButton(
      tooltip: german ? 'Benachrichtigungen' : 'Notifications',
      onPressed: _open,
      icon: Badge(
        isLabelVisible: _unread > 0,
        backgroundColor: AppTheme.brandGold,
        textColor: AppTheme.emeraldDark,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        child: Icon(
          Icons.notifications_outlined,
          color: widget.color ?? AppTheme.emeraldDark,
        ),
      ),
    );
  }
}
