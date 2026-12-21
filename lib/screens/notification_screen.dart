import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api_service.dart';
import '../services/push_notifications.dart';
import '../widgets/app_header.dart';
import 'notification_detail_screen.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({
    super.key,
    required this.onUnread,
    this.initialNotification,
    this.request,
  });

  final ValueChanged<int> onUnread;
  final int? initialNotification;
  final NotificationRequest? request;

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  NotificationRequest get _send =>
      widget.request ?? ApiService.instance.notificationRequest;
  List<Map<String, dynamic>> _items = [];
  String? _language;
  int? _next;
  int _unreadCount = 0;
  int _request = 0;
  bool _unread = false;
  bool _loading = true;
  bool _error = false;
  bool _marking = false;
  bool _handledInitial = false;
  bool _acknowledged = false;
  StreamSubscription<void>? _push;

  String _text(String en, String de) => _language == 'de' ? de : en;

  @override
  void initState() {
    super.initState();
    _push = PushNotifications.instance.updates.stream.listen((_) => _load());
  }

  @override
  void dispose() {
    _push?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (_language != language) {
      _language = language;
      _load();
      final id = widget.initialNotification;
      if (!_handledInitial && id != null && id > 0) {
        _handledInitial = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openInitial(id);
        });
      }
    }
  }

  Future<void> _load({bool more = false}) async {
    final before = more ? _next : null;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final data = await _send(
        'GET',
        'notifications?unread=${_unread ? 1 : 0}${before == null ? '' : '&before=$before'}',
      );
      if (!mounted || request != _request) return;
      final items = (data['items'] as List).cast<Map<String, dynamic>>();
      setState(() {
        _items = more ? [..._items, ...items] : items;
        _next = (data['next'] as num?)?.toInt();
        _unreadCount = (data['unread'] as num).toInt();
        _loading = false;
      });
      if (!_acknowledged && !more && !_unread && items.isNotEmpty) {
        _acknowledged = true;
        try {
          final ack = await _send('POST', 'notifications/acknowledge',
              body: {'through_id': items.first['id']});
          final badge = (ack['badge'] as num).toInt();
          PushNotifications.instance.updates.add(null);
          if (mounted) widget.onUnread(badge);
        } catch (_) {
          _acknowledged = false;
        }
      }
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  Future<bool> _read([Map<String, dynamic>? item]) async {
    if (_marking) return false;
    setState(() => _marking = true);
    try {
      final path = item == null
          ? 'notifications/read-all'
          : 'notifications/${item['id']}/read';
      final data = await _send('POST', path);
      if (!mounted) return false;
      setState(() {
        _unreadCount = (data['unread'] as num).toInt();
        for (final row in _items) {
          if (item == null || row['id'] == item['id']) {
            row['read_at'] ??= DateTime.now().toIso8601String();
          }
        }
        if (_unread) {
          _items.removeWhere((row) => row['read_at'] != null);
        }
      });
      await _load();
      return mounted;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _text(
                'Could not mark as read',
                'Konnte nicht als gelesen markiert werden',
              ),
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  Future<void> _openInitial(int id) async {
    try {
      final item = await _send('GET', 'notifications/$id');
      if (mounted) await _open(item, fromDetail: true);
    } catch (_) {
      // The notification may no longer belong to the current session.
    }
  }

  Future<void> _open(
    Map<String, dynamic> item, {
    bool fromDetail = false,
  }) async {
    var detail = item;
    if (!fromDetail && item['type'] == 'order' && item['details'] == null) {
      try {
        final fetched = await _send('GET', 'notifications/${item['id']}');
        if (fetched['title'] is String && fetched['message'] is String) {
          detail = fetched;
        }
      } catch (_) {
        // The message already loaded in the inbox is still available.
      }
    }
    if (!mounted) return;
    if (item['read_at'] == null) await _read(item);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationDetailScreen(
          notification: detail,
          timestamp: _timestamp(item),
        ),
      ),
    );
  }

  String _timestamp(Map<String, dynamic> item) {
    final date = DateTime.tryParse('${item['created_at']}')?.toLocal();
    return date == null
        ? ''
        : DateFormat.yMMMd(_language).add_jm().format(date);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppHeader(
        title: _text('Notifications', 'Benachrichtigungen'),
        showSettings: false,
        showProfile: false,
        showAdmin: false,
        actions: [
          IconButton(
            tooltip: _text('Mark all as read', 'Alle als gelesen markieren'),
            onPressed: _marking ? null : () => _read(),
            icon: const Icon(Icons.done_all),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(_text('All', 'Alle'))),
                ButtonSegment(
                  value: true,
                  label: Text(
                    _unreadCount == 0
                        ? _text('Unread', 'Ungelesen')
                        : "${_text('Unread', 'Ungelesen')} · $_unreadCount",
                  ),
                ),
              ],
              selected: {_unread},
              onSelectionChanged: (selected) {
                setState(() {
                  _unread = selected.single;
                  _items = [];
                  _next = null;
                });
                _load();
              },
            ),
          ),
          if (_loading && _items.isEmpty)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  children: [
                    if (_error)
                      TextButton(
                        onPressed: _load,
                        child: Text(
                          _text(
                            'Could not load. Retry',
                            'Laden fehlgeschlagen. Erneut versuchen',
                          ),
                        ),
                      ),
                    if (_items.isEmpty && !_error)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            _text(
                              'No notifications',
                              'Keine Benachrichtigungen',
                            ),
                          ),
                        ),
                      ),
                    for (final item in _items) _tile(item),
                    if (_next != null)
                      TextButton(
                        onPressed: _loading ? null : () => _load(more: true),
                        child: Text(_text('Load more', 'Mehr laden')),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> item) {
    final unread = item['read_at'] == null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = switch (item['type']) {
      'order' => Icons.local_shipping_outlined,
      'discount' => Icons.sell_outlined,
      'membership_purchase' ||
      'membership_event' => Icons.card_membership_outlined,
      'voucher_purchase' || 'voucher_event' => Icons.card_giftcard_outlined,
      'refund' => Icons.receipt_long_outlined,
      'account' => Icons.security_outlined,
      _ => Icons.campaign_outlined,
    };
    return Card.outlined(
      elevation: 0,
      color: unread ? colors.surfaceContainerLow : colors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        leading: Badge(
          isLabelVisible: unread,
          backgroundColor: colors.primary,
          child: Icon(icon, color: colors.onSurfaceVariant),
        ),
        title: Text(
          item['title'] as String,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item['message'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                _timestamp(item),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        trailing: unread
            ? IconButton(
                tooltip: _text('Mark as read', 'Als gelesen markieren'),
                onPressed: _marking ? null : () => _read(item),
                icon: const Icon(Icons.done),
              )
            : null,
        onTap: () => _open(item),
      ),
    );
  }
}
