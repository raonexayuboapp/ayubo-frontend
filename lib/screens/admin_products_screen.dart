import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/snackbar_service.dart';
import '../utils/localized_content.dart';
import '../utils/money.dart';
import 'admin_product_form_screen.dart';

typedef ProductListData = Map<String, dynamic>;

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key, this.api});

  final ApiService? api;

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  static const _statuses = ['', 'draft', 'published', 'archived'];

  ApiService get _api => widget.api ?? ApiService.instance;
  int? _deletingId;
  bool _deleteInFlight = false;

  final _search = TextEditingController();
  List<ProductListData> _products = [];
  String _status = '';
  int _page = 1;
  int _total = 0;
  bool _loading = true;
  String? _error;
  String? _loadedLanguage;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (_loadedLanguage == null) {
      _loadedLanguage = language;
      return;
    }
    if (_loadedLanguage != language) {
      _loadedLanguage = language;
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (reset) _page = 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.adminListProducts(
        search: _search.text.trim(),
        status: _status,
        page: _page,
        lang: _loadedLanguage ?? currentAppLocale,
      );
      final list = (data['products'] as List<dynamic>)
          .cast<ProductListData>()
          .where(
            (p) =>
                p['product_type'] != 'gift_voucher' &&
                p['product_type'] != 'membership',
          )
          .toList();
      if (!mounted) return;
      setState(() {
        _products = reset ? list : [..._products, ...list];
        _total = (data['meta'] as Map<String, dynamic>)['total'] as int;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _openForm([int? productId]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminProductFormScreen(productId: productId),
      ),
    );
    if (saved == true && mounted) _load(reset: true);
  }

  Future<void> _deleteProduct(ProductListData product) async {
    if (_deletingId != null || _loading) return;
    final id = product['id'] as int;
    final l10n = AppLocalizations.of(context)!;
    // Guard the confirmation as well as the request against duplicate taps.
    setState(() => _deletingId = id);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.adminDeleteProductTitle),
          content: Text(
            l10n.adminDeleteProductConfirm(
              localizedProductName(product, context: context),
              '$id',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.delete),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() => _deleteInFlight = true);
      final outcome = await _api.adminDeleteProduct(id);
      if (!mounted) return;
      SnackbarService.showMessage(
        outcome == 'archived'
            ? l10n.adminProductArchivedOnDelete
            : l10n.adminProductDeleted,
        context: context,
      );
      // Clear stale results before fetching so a failed refresh cannot show a
      // deleted product as editable or deletable.
      setState(() => _products = []);
      await _load(reset: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final message = switch (e.statusCode) {
        401 || 403 => l10n.adminProductDeleteForbidden,
        404 => l10n.adminProductDeleteNotFound,
        409 => l10n.adminProductDeleteInUse,
        503 => l10n.adminProductDeleteBusy,
        422 =>
          e.fieldErrors.isEmpty ? e.message : e.fieldErrors.values.join('\n'),
        null => l10n.adminProductDeleteNetworkError,
        _ => l10n.adminProductDeleteFailed,
      };
      SnackbarService.showMessage(message, context: context);
    } catch (_) {
      if (mounted) {
        SnackbarService.showMessage(
          l10n.adminProductDeleteFailed,
          context: context,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _deletingId = null;
          _deleteInFlight = false;
        });
      }
    }
  }

  Widget _buildStatusBadge(BuildContext context, String status) {
    final theme = Theme.of(context);
    final goldColor = theme.colorScheme.secondary;

    Color textColor;
    Color bgColor;

    switch (status) {
      case 'published':
        textColor = goldColor;
        bgColor = goldColor.withValues(alpha: 0.12);
        break;
      case 'archived':
        textColor = theme.colorScheme.onSurface.withValues(alpha: 0.4);
        bgColor = theme.colorScheme.onSurface.withValues(alpha: 0.05);
        break;
      default: // draft
        textColor = theme.colorScheme.onSurface.withValues(alpha: 0.7);
        bgColor = theme.colorScheme.onSurface.withValues(alpha: 0.08);
    }

    final label = localizedProductStatus(
      status.isEmpty ? 'draft' : status,
      context: context,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final goldColor = theme.colorScheme.secondary;
    final l10n = AppLocalizations.of(context);

    Widget body;
    if (_loading && _products.isEmpty) {
      body = Center(
        child: CircularProgressIndicator(color: goldColor, strokeWidth: 2),
      );
    } else if (_error != null && _products.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 40,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () => _load(reset: true),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l10n?.adminRetry ?? 'Retry'),
                style: TextButton.styleFrom(foregroundColor: goldColor),
              ),
            ],
          ),
        ),
      );
    } else if (_products.isEmpty) {
      body = Center(
        child: Text(
          l10n?.adminNoProductsFound ?? 'No products found.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      );
    } else {
      final hasMore = _products.length < _total;
      body = ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _products.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, __) => Divider(
          height: 1,
          indent: 20,
          endIndent: 20,
          color: theme.dividerColor.withValues(alpha: 0.15),
        ),
        itemBuilder: (_, i) {
          if (i == _products.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: _loading
                    ? CircularProgressIndicator(
                        color: goldColor,
                        strokeWidth: 2,
                      )
                    : TextButton(
                        onPressed: () {
                          _page++;
                          _load(reset: false);
                        },
                        child: Text(
                          l10n?.adminLoadMore ?? 'Load more',
                          style: TextStyle(
                            color: goldColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
            );
          }
          final p = _products[i];
          final price = p['price_cents'] as int?;
          final status = p['status'] as String? ?? 'draft';
          final name = localizedProductName(p, context: context);
          final noActiveVariantText =
              l10n?.adminNoActiveVariant ?? 'No active variant';
          final variantsText = l10n?.adminVariants ?? 'variant(s)';

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 6,
            ),
            onTap: _deletingId != null
                ? null
                : () {
                    if (p['product_type'] == 'membership') {
                      SnackbarService.showMessage(
                        l10n?.adminMembershipsManagedUnder ??
                            'Memberships are managed under Admin > Membership plans.',
                        context: context,
                      );
                      return;
                    }
                    _openForm(p['id'] as int);
                  },
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.inventory_2_outlined,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                size: 20,
              ),
            ),
            title: Text(
              name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: Text(
                '${price == null ? noActiveVariantText : formatCents(price)} · ${p['variant_count']} $variantsText',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildStatusBadge(context, status),
                if (_deleteInFlight && _deletingId == p['id'])
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: l10n!.adminDeletingProduct,
                      ),
                    ),
                  )
                else
                  IconButton(
                    tooltip: l10n!.delete,
                    onPressed: _deletingId != null || _loading
                        ? null
                        : () => _deleteProduct(p),
                    icon: Icon(
                      Icons.delete_outline,
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${l10n?.adminProducts ?? 'Products'} ($_total)'),
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(reset: true),
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                prefixIcon: Icon(
                  Icons.search,
                  size: 20,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
                hintText:
                    l10n?.adminSearchProductsHint ??
                    'Search by name, SKU or slug...',
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 0,
                  horizontal: 16,
                ),
                suffixIcon: _search.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _search.clear();
                          _load(reset: true);
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final s in _statuses)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        s.isEmpty
                            ? (l10n?.adminAll ?? 'All')
                            : localizedProductStatus(s, context: context),
                      ),
                      selected: _status == s,
                      showCheckmark: false,
                      side: BorderSide(
                        color: _status == s
                            ? goldColor
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.15,
                              ),
                      ),
                      selectedColor: goldColor.withValues(alpha: 0.15),
                      labelStyle: TextStyle(
                        fontSize: 13,
                        color: _status == s
                            ? goldColor
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.7,
                              ),
                        fontWeight: _status == s
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      onSelected: (_) {
                        setState(() => _status = s);
                        _load(reset: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: body),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: goldColor,
        elevation: 2,
        icon: const Icon(Icons.add, size: 20),
        label: Text(
          l10n?.adminNewProduct ?? 'New product',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
