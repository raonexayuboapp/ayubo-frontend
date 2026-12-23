import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../widgets/app_header.dart';

const _campaigns = 'admin/notifications';
NotificationRequest get _defaultRequest =>
    ApiService.instance.notificationRequest;

class AdminNotificationsScreen extends StatefulWidget {
  const AdminNotificationsScreen({super.key, this.request});

  final NotificationRequest? request;

  @override
  State<AdminNotificationsScreen> createState() =>
      _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen> {
  final List<Map<String, dynamic>> _items = [];
  int? _next;
  String _view = 'drafts';
  bool _loading = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final data = await (widget.request ?? _defaultRequest)(
        'GET',
        '$_campaigns?view=$_view${more ? '&before=$_next' : ''}',
      );
      if (!mounted) return;
      setState(() {
        if (!more) _items.clear();
        _items.addAll((data['items'] as List).cast<Map<String, dynamic>>());
        _next = (data['next'] as num?)?.toInt();
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => _CampaignEditor(
          row: row,
          request: widget.request ?? _defaultRequest,
        ),
      ),
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final status = switch (result) {
      'sent' => l10n.adminNotificationSubmitted,
      'saved' => l10n.adminNotificationSaved,
      'deleted' => l10n.adminNotificationDeleted,
      _ => null,
    };
    if (status != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(status)));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppHeader(
        title: l10n.adminNotificationTitle,
        showSettings: false,
        showAdmin: false,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: Text(l10n.adminNotificationNew),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'drafts',
                      label: Text(l10n.adminNotificationDrafts),
                    ),
                    ButtonSegment(
                      value: 'history',
                      label: Text(l10n.adminNotificationHistory),
                    ),
                  ],
                  selected: {_view},
                  onSelectionChanged: _loading
                      ? null
                      : (selection) {
                          setState(() {
                            _view = selection.single;
                            _items.clear();
                            _next = null;
                          });
                          _load();
                        },
                ),
              ),
            ),
            if (_loading)
              LinearProgressIndicator(
                semanticsLabel: l10n.adminNotificationLoading,
              ),
            if (_error)
              TextButton(
                onPressed: _load,
                child: Text(l10n.adminNotificationLoadFailed),
              ),
            if (!_loading && !_error && _items.isEmpty)
              ListTile(
                title: Text(
                  _view == 'drafts'
                      ? l10n.adminNotificationEmptyDrafts
                      : l10n.adminNotificationEmptyHistory,
                ),
              ),
            for (final row in _items)
              ListTile(
                leading: Icon(
                  row['status'] == 'draft'
                      ? Icons.edit_note
                      : Icons.campaign_outlined,
                ),
                title: Text(
                  _campaignTitle(row['payload']['title'] as Map, l10n),
                ),
                subtitle: Text(switch (row['status']) {
                  'draft' => l10n.adminNotificationDraft,
                  'pending' => l10n.adminNotificationQueued,
                  'sent' => l10n.adminNotificationSent(
                    int.tryParse('${row['payload']['published_count']}') ?? 0,
                  ),
                  _ => l10n.adminNotificationFailed,
                }),
                onTap: () => _edit(row),
              ),
            if (_next != null)
              TextButton(
                onPressed: _loading ? null : () => _load(more: true),
                child: Text(l10n.adminNotificationMore),
              ),
          ],
        ),
      ),
    );
  }

  String _campaignTitle(Map titles, AppLocalizations l10n) {
    for (final language in [l10n.localeName, 'en', 'de']) {
      final title = titles[language];
      if (title is String && title.isNotEmpty) return title;
    }
    return l10n.adminNotificationUntitled;
  }
}

class _CampaignEditor extends StatefulWidget {
  const _CampaignEditor({this.row, required this.request});

  final NotificationRequest request;

  final Map<String, dynamic>? row;

  @override
  State<_CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends State<_CampaignEditor> {
  final _form = GlobalKey<FormState>();
  final _fields = List.generate(4, (_) => TextEditingController());
  final _search = TextEditingController();
  final Map<int, String> _recipients = {};
  List<Map<String, dynamic>> _matches = [];
  Timer? _debounce;
  int _searchRequest = 0;
  int? _id;
  bool _all = true;
  String _classification = 'promotional';
  bool _searching = false;
  bool _searchError = false;
  bool _searchDone = false;
  bool _busy = false;

  bool get _editable => widget.row == null || widget.row!['status'] == 'draft';

  @override
  void initState() {
    super.initState();
    final row = widget.row;
    if (row == null) return;
    _id = int.parse('${row['id']}');
    final payload = row['payload'] as Map;
    _classification = payload['classification'] == 'service' ? 'service' : 'promotional';
    _fields[0].text = '${payload['title']['en']}';
    _fields[1].text = '${payload['message']['en']}';
    _fields[2].text = '${payload['title']['de']}';
    _fields[3].text = '${payload['message']['de']}';
    final labels = payload['recipient_labels'] as Map? ?? {};
    for (final recipient in payload['recipients'] as List) {
      final id = int.parse('$recipient');
      _recipients[id] = '${labels['$id'] ?? ''}';
    }
    _all = payload['audience'] == null
        ? _recipients.isEmpty
        : payload['audience'] == 'all';
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    for (final controller in _fields) {
      controller.dispose();
    }
    super.dispose();
  }

  int? _nextSearchPage;

  void _searchChanged(String value) {
    _debounce?.cancel();
    final request = ++_searchRequest;
    final term = value.trim();
    setState(() {
      _matches = [];
      _nextSearchPage = null;
      _searching = term.isNotEmpty;
      _searchDone = false;
      _searchError = false;
    });
    if (term.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _loadCustomers(term, request, 1);
    });
  }

  Future<void> _loadCustomers(String term, int request, int page) async {
    setState(() {
      _searching = true;
      _searchError = false;
    });
    try {
      final data = await widget.request(
        'GET',
        '$_campaigns/customers?search=${Uri.encodeQueryComponent(term)}&page=$page',
      );
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _matches.addAll((data['items'] as List).cast<Map<String, dynamic>>());
        _nextSearchPage = (data['next_page'] as num?)?.toInt();
        _searching = false;
        _searchDone = true;
      });
    } catch (_) {
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _searching = false;
        _searchError = true;
      });
    }
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final l10n = AppLocalizations.of(context)!;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(child: Text(message)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(l10n.adminNotificationCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _submit({bool send = false, bool delete = false}) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    if (send && !_form.currentState!.validate()) return;
    if (send && !_all && _recipients.isEmpty) {
      _show(l10n.adminNotificationChoose);
      return;
    }
    setState(() => _busy = true);
    try {
      var audience = _all
          ? l10n.adminNotificationAllEligible
          : l10n.adminNotificationSelected(_recipients.length);
      if (send && _all) {
        final count = await widget.request(
          'GET',
          '$_campaigns/customers?count=1',
        );
        audience = l10n.adminNotificationAllCount(
          (count['count'] as num).toInt(),
        );
      }
      if (!mounted) return;
      if (send &&
          !await _confirm(
            l10n.adminNotificationConfirmSend,
            '$audience\n${_classification == 'service' ? (l10n.localeName.startsWith('de') ? 'Wichtige Servicemitteilung' : 'Important service announcement') : (l10n.localeName.startsWith('de') ? 'Werbung' : 'Promotional')}\n\n${l10n.adminNotificationEnglish}\n${_fields[0].text}\n${_fields[1].text}\n\n${l10n.adminNotificationGerman}\n${_fields[2].text}\n${_fields[3].text}',
            l10n.adminNotificationSend,
          )) {
        return;
      }
      if (delete &&
          !await _confirm(
            l10n.adminNotificationConfirmDelete,
            _fields[0].text,
            l10n.adminNotificationDelete,
          )) {
        return;
      }
      if (!mounted) return;
      if (delete) {
        await widget.request('DELETE', '$_campaigns/$_id');
      } else {
        final body = {
          'audience': _all ? 'all' : 'specific',
          'classification': _classification,
          'recipients': _all ? <int>[] : _recipients.keys.toList(),
          'title': {'en': _fields[0].text, 'de': _fields[2].text},
          'message': {'en': _fields[1].text, 'de': _fields[3].text},
        };
        final data = await widget.request(
          _id == null ? 'POST' : 'PATCH',
          _id == null ? _campaigns : '$_campaigns/$_id',
          body: body,
        );
        _id = int.parse('${data['id']}');
        if (send) {
          await widget.request('POST', '$_campaigns/$_id/send');
        }
      }
      if (mounted) {
        Navigator.pop(
          context,
          delete
              ? 'deleted'
              : send
              ? 'sent'
              : 'saved',
        );
      }
    } catch (_) {
      if (mounted) {
        _show(
          delete
              ? l10n.adminNotificationDeleteFailed
              : send
              ? l10n.adminNotificationSendFailed
              : l10n.adminNotificationSaveFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final enabled = _editable && !_busy;
    return Scaffold(
      appBar: AppHeader(
        title: _editable
            ? l10n.adminNotificationEditor
            : l10n.adminNotificationDetails,
        showSettings: false,
        showAdmin: false,
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _classification,
              decoration: InputDecoration(labelText: l10n.localeName.startsWith('de') ? 'Benachrichtigungsart' : 'Notification type'),
              items: [
                DropdownMenuItem(value: 'promotional', child: Text(l10n.localeName.startsWith('de') ? 'Werbung (Einwilligung erforderlich)' : 'Promotional (consent required)')),
                DropdownMenuItem(value: 'service', child: Text(l10n.localeName.startsWith('de') ? 'Wichtige Servicemitteilung' : 'Important service announcement')),
              ],
              onChanged: enabled ? (value) => setState(() => _classification = value!) : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<bool>(
              initialValue: _all,
              decoration: InputDecoration(
                labelText: l10n.adminNotificationRecipients,
              ),
              items: [
                DropdownMenuItem(
                  value: true,
                  child: Text(l10n.adminNotificationAll),
                ),
                DropdownMenuItem(
                  value: false,
                  child: Text(l10n.adminNotificationSpecific),
                ),
              ],
              onChanged: enabled
                  ? (value) => setState(() => _all = value!)
                  : null,
            ),
            if (!_all) ...[
              if (_editable)
                TextField(
                  controller: _search,
                  enabled: enabled,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: l10n.adminNotificationSearch,
                  ),
                  onChanged: _searchChanged,
                ),
              if (_searching)
                LinearProgressIndicator(
                  semanticsLabel: l10n.adminNotificationSearching,
                ),
              if (_searchError)
                TextButton(
                  onPressed: () => _searchChanged(_search.text),
                  child: Text(l10n.adminNotificationSearchFailed),
                ),
              if (_searchDone && _matches.isEmpty)
                Text(l10n.adminNotificationNoMatches),
              for (final match in _matches)
                CheckboxListTile(
                  title: Text('${match['first_name']} ${match['last_name']}'),
                  subtitle: Text('${match['email']}'),
                  value: _recipients.containsKey(int.parse('${match['id']}')),
                  onChanged: enabled
                      ? (selected) {
                          final id = int.parse('${match['id']}');
                          setState(() {
                            if (selected == true && _recipients.length < 250) {
                              _recipients[id] =
                                  '${match['first_name']} ${match['last_name']}';
                            } else if (selected == false) {
                              _recipients.remove(id);
                            }
                          });
                        }
                      : null,
                ),
              if (_nextSearchPage != null)
                TextButton(
                  onPressed: _searching
                      ? null
                      : () => _loadCustomers(
                          _search.text.trim(),
                          _searchRequest,
                          _nextSearchPage!,
                        ),
                  child: Text(l10n.adminNotificationMoreCustomers),
                ),
              Text(l10n.adminNotificationSelected(_recipients.length)),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in _recipients.entries)
                    InputChip(
                      label: Text(
                        entry.value.isEmpty
                            ? l10n.adminNotificationCustomer(entry.key)
                            : entry.value,
                      ),
                      onDeleted: enabled
                          ? () => setState(() => _recipients.remove(entry.key))
                          : null,
                    ),
                ],
              ),
            ],
            for (final (index, label) in [
              l10n.adminNotificationEnglishTitle,
              l10n.adminNotificationEnglishMessage,
              l10n.adminNotificationGermanTitle,
              l10n.adminNotificationGermanMessage,
            ].indexed)
              TextFormField(
                controller: _fields[index],
                enabled: enabled,
                maxLines: index.isEven ? 1 : 4,
                maxLength: index.isEven ? 150 : 2000,
                decoration: InputDecoration(labelText: label),
                validator: (value) => value?.trim().isNotEmpty == true
                    ? null
                    : l10n.adminNotificationRequired,
              ),
            if (_editable)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: enabled ? _submit : null,
                      child: Text(l10n.adminNotificationSave),
                    ),
                    FilledButton(
                      onPressed: enabled ? () => _submit(send: true) : null,
                      child: Text(l10n.adminNotificationReview),
                    ),
                    if (_id != null)
                      TextButton(
                        onPressed: enabled ? () => _submit(delete: true) : null,
                        child: Text(l10n.adminNotificationDeleteDraft),
                      ),
                  ],
                ),
              ),
            if (_busy && ModalRoute.isCurrentOf(context) != false)
              LinearProgressIndicator(
                semanticsLabel: l10n.adminNotificationWorking,
              ),
          ],
        ),
      ),
    );
  }
}
