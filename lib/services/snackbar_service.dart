import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Centralized global snackbar manager.
///
/// Ensures:
/// - Only one snackbar is visible at a time (no queuing).
/// - Every snackbar automatically dismisses when its [SnackBar.duration] expires,
///   even if an action button is present or accessibility navigation is active.
/// - All visible and queued snackbars are dismissed on route transitions.
class SnackbarService {
  SnackbarService._();

  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static Timer? _dismissTimer;
  static int _activeId = 0;

  static void _cancelTimer() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
  }

  static ScaffoldMessengerState? _resolveMessenger(BuildContext? context) {
    final root = messengerKey.currentState;
    if (root != null && root.mounted) {
      return root;
    }
    if (context != null && context.mounted) {
      final scoped = ScaffoldMessenger.maybeOf(context);
      if (scoped != null && scoped.mounted) {
        return scoped;
      }
    }
    return null;
  }

  /// Replaces any active/queued snackbars and shows [snackBar].
  ///
  /// Uses [messengerKey] when attached to the root [MaterialApp], falling back
  /// to [context] for isolated widget tests.
  static void show(SnackBar snackBar, {BuildContext? context}) {
    _activeId++;
    final currentId = _activeId;
    _cancelTimer();

    final messenger = _resolveMessenger(context);
    if (messenger == null || !messenger.mounted) return;

    messenger
      ..removeCurrentSnackBar()
      ..clearSnackBars();

    final controller = messenger.showSnackBar(snackBar);
    controller.closed.whenComplete(() {
      if (currentId == _activeId) {
        _cancelTimer();
      }
    });

    final duration = snackBar.duration;
    if (duration > Duration.zero) {
      _dismissTimer = Timer(duration, () {
        if (currentId != _activeId) return;
        _dismissTimer = null;

        final target = messenger.mounted
            ? messenger
            : messengerKey.currentState;
        if (target != null && target.mounted) {
          target
            ..hideCurrentSnackBar()
            ..clearSnackBars();
        }
      });
    }
  }

  /// Convenience helper for displaying a styled text snackbar.
  static void showMessage(
    String message, {
    BuildContext? context,
    Duration duration = const Duration(seconds: 4),
    Color? backgroundColor,
    SnackBarBehavior? behavior,
    ShapeBorder? shape,
    SnackBarAction? action,
  }) {
    show(
      SnackBar(
        content: Text(message),
        duration: duration,
        backgroundColor: backgroundColor,
        behavior: behavior,
        shape: shape,
        action: action,
      ),
      context: context,
    );
  }

  /// Immediately dismisses any visible snackbar and clears all queued snackbars.
  static void dismissAll({BuildContext? context}) {
    _activeId++;
    final dismissId = _activeId;
    _cancelTimer();

    void perform() {
      if (dismissId != _activeId) return;

      final root = messengerKey.currentState;
      if (root != null && root.mounted) {
        root
          ..removeCurrentSnackBar()
          ..clearSnackBars();
      }

      if (context != null && context.mounted) {
        final scoped = ScaffoldMessenger.maybeOf(context);
        if (scoped != null && scoped.mounted && scoped != root) {
          scoped
            ..removeCurrentSnackBar()
            ..clearSnackBars();
        }
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => perform());
    } else {
      perform();
    }
  }
}

/// Dismisses any visible or queued snackbars whenever navigation occurs.
class SnackbarNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (previousRoute != null) {
      SnackbarService.dismissAll();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    SnackbarService.dismissAll();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    SnackbarService.dismissAll();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    SnackbarService.dismissAll();
  }
}
