import 'dart:convert';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../utils/category_tree.dart';
import '../utils/localized_content.dart';
import '../widgets/image_manager.dart';
import '../widgets/loading_button.dart';

typedef CategoryData = Map<String, dynamic>;

class AdminCategoryFormScreen extends StatefulWidget {
  final int? categoryId; // null = create, otherwise edit

  final ApiService? api;

  const AdminCategoryFormScreen({super.key, this.categoryId, this.api});

  @override
  State<AdminCategoryFormScreen> createState() =>
      _AdminCategoryFormScreenState();
}

class _AdminCategoryFormScreenState extends State<AdminCategoryFormScreen> {
  final _form = GlobalKey<FormState>();

  final _slug = TextEditingController();

  // English translation
  final _nameEn = TextEditingController();
  final _descEn = TextEditingController();

  // German translation
  final _nameDe = TextEditingController();
  final _descDe = TextEditingController();

  final _sort = TextEditingController(text: '0');

  int? _parentId;
  bool _active = true;
  List<ProductImageData> _images = [];
  bool _imageBusy = false;
  int? _originalImageId;
  String? _originalFields;

  List<CategoryData> _all = [];
  Set<int> _blocked = {};

  bool _loadingData = true;
  String? _loadError;

  bool _saving = false;
  String? _error;

  Map<String, String> _serverErrors = {};

  ApiService get _api => widget.api ?? ApiService.instance;

  bool get _editing => widget.categoryId != null;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_slug, _nameEn, _descEn, _nameDe, _descDe, _sort]) {
      c.dispose();
    }

    super.dispose();
  }

  Future<void> _init() async {
    try {
      final results = await Future.wait<Object>([
        _api.adminCategories(),
        if (_editing) _api.adminGetCategory(widget.categoryId!),
      ]);

      if (!mounted) return;

      final all = (results[0] as List<dynamic>).cast<CategoryData>();

      if (_editing) {
        final c = results[1] as CategoryData;

        final rawTranslations = c['translations'];

        final translations = rawTranslations is Map
            ? rawTranslations
            : <String, dynamic>{};

        final en = translations['en'] is Map
            ? Map<String, dynamic>.from(translations['en'] as Map)
            : <String, dynamic>{};

        final de = translations['de'] is Map
            ? Map<String, dynamic>.from(translations['de'] as Map)
            : <String, dynamic>{};

        _slug.text = c['slug'] as String;

        _nameEn.text = (en['name'] as String?) ?? '';
        _descEn.text = (en['description'] as String?) ?? '';

        _nameDe.text = (de['name'] as String?) ?? '';
        _descDe.text = (de['description'] as String?) ?? '';

        _sort.text = '${c['sort_order']}';

        _parentId = c['parent_id'] as int?;
        _active = c['active'] == true;
        _originalFields = jsonEncode(_categoryFields());
        _originalImageId = c['image_media_id'] as int?;
        if (_originalImageId != null) {
          _images = [
            {'id': _originalImageId, 'url': c['image_url']},
          ];
        }

        _blocked = categoryAndDescendants(all, widget.categoryId!);
      }

      setState(() {
        _all = all;
        _loadingData = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _loadError = e.message;
        _loadingData = false;
      });
    }
  }

  // ---------- validation ----------

  String? _vSlug(String? v) {
    final s = (v ?? '').trim();

    return RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(s) && s.length <= 190
        ? null
        : 'Lowercase letters and numbers separated by single hyphens.';
  }

  String? _vNameEn(String? v) {
    final s = (v ?? '').trim();

    return s.isEmpty || s.length > 190
        ? 'English name must be 1 to 190 characters.'
        : null;
  }

  String? _vNameDe(String? v) {
    final s = (v ?? '').trim();

    return s.length > 190
        ? 'German name must not exceed 190 characters.'
        : null;
  }

  String? _vDesc(String? v) {
    return (v ?? '').trim().length > 2000 ? 'Maximum 2000 characters.' : null;
  }

  String? _vSort(String? v) {
    final n = int.tryParse((v ?? '').trim());

    return n == null || n < 0 || n > 10000
        ? 'Enter a whole number from 0 to 10000.'
        : null;
  }

  // ---------- server error handling ----------

  bool _isFieldKey(String k) {
    return const {
          'slug',
          'parent_id',
          'sort_order',
          'active',
          'image_media_id',
        }.contains(k) ||
        k.startsWith('translations.en.') ||
        k.startsWith('translations.de.');
  }

  // ---------- save ----------

  Map<String, dynamic> _categoryFields() {
    final descriptionEn = _descEn.text.trim();
    final descriptionDe = _descDe.text.trim();

    return <String, dynamic>{
      'slug': _slug.text.trim(),
      'parent_id': _parentId,
      'sort_order': int.tryParse(_sort.text.trim()),
      'active': _active,
      'translations': {
        'en': {
          'name': _nameEn.text.trim(),
          'description': descriptionEn.isEmpty ? null : descriptionEn,
        },
        'de': {
          'name': _nameDe.text.trim(),
          'description': descriptionDe.isEmpty ? null : descriptionDe,
        },
      },
    };
  }

  Future<void> _save() async {
    if (_saving || _imageBusy) return;
    setState(() {
      _error = null;
      _serverErrors = {};
    });

    final fields = _categoryFields();
    final imageId = _images.isEmpty ? null : _images.single['id'] as int;
    final imageChanged = imageId != _originalImageId;
    final imageOnly =
        _editing && imageChanged && jsonEncode(fields) == _originalFields;
    if (!imageOnly && !_form.currentState!.validate()) return;

    final body = <String, dynamic>{
      if (!imageOnly) ...fields,
      if (imageChanged) 'image_media_id': imageId,
    };
    setState(() => _saving = true);

    try {
      if (_editing) {
        await _api.adminUpdateCategory(widget.categoryId!, body);
      } else {
        await _api.adminCreateCategory(body);
      }

      if (!mounted) return;

      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;

      final errs = e.fieldErrors;

      final general = errs.entries
          .where((x) => !_isFieldKey(x.key))
          .map((x) => x.value)
          .join('\n');

      setState(() {
        _serverErrors = errs;
        _error = errs.isEmpty ? e.message : (general.isEmpty ? null : general);
        _saving = false;
      });
    }
  }

  // ---------- UI helpers ----------

  Widget _text(
    String serverKey,
    String label,
    TextEditingController c,
    String? Function(String?) validator, {
    int maxLines = 1,
    TextInputType? type,
    String? helper,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: c,
        maxLines: maxLines,
        keyboardType: type,
        textInputAction: maxLines == 1
            ? TextInputAction.next
            : TextInputAction.newline,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: validator,
        forceErrorText: _serverErrors[serverKey],
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          alignLabelWithHint: maxLines > 1,
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {String? subtitle, IconData? icon}) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, color: theme.colorScheme.secondary, size: 21),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _translationSection({
    required String title,
    required String subtitle,
    required String languageCode,
    required TextEditingController nameController,
    required TextEditingController descriptionController,
    required String? Function(String?) nameValidator,
    required bool requiredLanguage,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: requiredLanguage
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  requiredLanguage ? 'Required' : 'Optional',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          _text(
            'translations.$languageCode.name',
            l10n?.adminCategoryName ?? 'Name',
            nameController,
            nameValidator,
            helper: requiredLanguage
                ? 'Required. Maximum 190 characters.'
                : 'Maximum 190 characters.',
          ),
          _text(
            'translations.$languageCode.description',
            l10n?.adminCategoryDescription ?? 'Description',
            descriptionController,
            _vDesc,
            maxLines: 3,
            helper: 'Optional. Maximum 2000 characters.',
          ),
        ],
      ),
    );
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final goldColor = theme.colorScheme.secondary;
    final l10n = AppLocalizations.of(context);

    if (_loadingData) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            _editing
                ? (l10n?.adminEditCategory ?? 'Edit category')
                : (l10n?.adminNewCategory ?? 'New category'),
          ),
        ),
        body: Center(child: CircularProgressIndicator(color: goldColor)),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            _editing
                ? (l10n?.adminEditCategory ?? 'Edit category')
                : (l10n?.adminNewCategory ?? 'New category'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 48,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 12),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _loadingData = true;
                      _loadError = null;
                    });
                    _init();
                  },
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(l10n?.adminRetry ?? 'Retry'),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: goldColor),
                    foregroundColor: goldColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? (l10n?.adminEditCategory ?? 'Edit category')
              : (l10n?.adminNewCategory ?? 'New category'),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            // Basic information
            _sectionTitle(
              l10n?.adminBasicInfo ?? 'Basic information',
              subtitle: 'Category identifier and organisation.',
              icon: Icons.category_outlined,
            ),

            _text(
              'slug',
              l10n?.adminSlug ?? 'Slug (URL name)',
              _slug,
              _vSlug,
              helper: 'e.g. organic-skincare',
            ),

            _sectionTitle(
              l10n?.adminCategoryImage ?? 'Category image',
              icon: Icons.image_outlined,
            ),
            ImageManager(
              images: _images,
              singleImage: true,
              enabled: !_saving,
              onChanged: (images) => setState(() {
                _images = images;
                _serverErrors.remove('image_media_id');
              }),
              onBusyChanged: (busy) => setState(() => _imageBusy = busy),
            ),
            if (_serverErrors.containsKey('image_media_id'))
              Text(
                l10n?.adminCategoryImageUnavailable ??
                    'Choose an available image.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            const SizedBox(height: 16),

            // English translation
            _translationSection(
              title: 'English',
              subtitle: l10n?.adminEnglishTranslation ?? 'Default language',
              languageCode: 'en',
              nameController: _nameEn,
              descriptionController: _descEn,
              nameValidator: _vNameEn,
              requiredLanguage: true,
            ),

            // German translation
            _translationSection(
              title: 'German',
              subtitle: l10n?.adminGermanTranslation ?? 'German translation',
              languageCode: 'de',
              nameController: _nameDe,
              descriptionController: _descDe,
              nameValidator: _vNameDe,
              requiredLanguage: false,
            ),

            // Category hierarchy
            _sectionTitle(
              l10n?.adminCategories ?? 'Category organisation',
              subtitle: 'Set the parent and display order.',
              icon: Icons.account_tree_outlined,
            ),

            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: DropdownButtonFormField<int?>(
                initialValue: _parentId,
                decoration: InputDecoration(
                  labelText: l10n?.adminParentCategory ?? 'Parent category',
                  errorText: _serverErrors['parent_id'],
                ),
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(l10n?.adminNoParent ?? 'None (top level)'),
                  ),
                  for (final (c, depth) in flattenCategories(_all))
                    if (!_blocked.contains(c['id']))
                      DropdownMenuItem<int?>(
                        value: c['id'] as int,
                        child: Text(
                          '${'– ' * depth}${localizedCategoryName(c, context: context)}',
                        ),
                      ),
                ],
                onChanged: (v) => setState(() => _parentId = v),
              ),
            ),

            _text(
              'sort_order',
              l10n?.adminSortOrder ?? 'Sort order',
              _sort,
              _vSort,
              type: TextInputType.number,
              helper: 'Lower numbers are shown first.',
            ),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: goldColor,
              activeTrackColor: goldColor,
              title: Text(
                l10n?.adminActive ?? 'Visible to customers',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),

            const SizedBox(height: 24),

            LoadingButton(
              label: _editing
                  ? (l10n?.saveChanges ?? 'Save changes')
                  : (l10n?.adminSaveCategory ?? 'Create category'),
              loading: _saving || _imageBusy,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
