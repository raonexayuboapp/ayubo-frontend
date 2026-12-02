import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/product_detail_screen.dart';
import '../../services/api_service.dart';
import '../../services/cart_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/money.dart';
import '../../widgets/app_bottom_bar.dart';
import '../../widgets/auth_prompt_dialog.dart';
import '../../widgets/favourite_button.dart';
import '../../widgets/product_image.dart';

typedef ProductData = Map<String, dynamic>;

class CompactProductCard extends StatefulWidget {
  final ProductData product;
  final Map<String, dynamic>? user;
  final double? width;
  final VoidCallback? onAddedToCart;

  const CompactProductCard({
    super.key,
    required this.product,
    required this.user,
    this.width,
    this.onAddedToCart,
  });

  @override
  State<CompactProductCard> createState() => _CompactProductCardState();
}

class _CompactProductCardState extends State<CompactProductCard> {
  bool _adding = false;

  static const _panelTop = Color(0xFF315020);
  static const _panelBottom = Color(0xFF142E1B);

  void _openDetail() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          productId: widget.product['id'] as int,
          title: widget.product['name'] as String? ?? 'Product',
        ),
      ),
    );
  }

  Future<void> _addToCart() async {
    if (_adding) return;

    final product = widget.product;

    final variants = product['variants'];
    int? variantId;

    if (variants is List && variants.isNotEmpty) {
      final firstVariant = variants.first;

      if (firstVariant is Map) {
        variantId = firstVariant['id'] as int?;
      }
    }

    variantId ??= product['id'] as int?;

    if (variantId == null) return;

    final name = product['name'] as String? ?? 'Product';

    final l10n = AppLocalizations.of(context);
    final isDe = l10n?.localeName.startsWith('de') ?? false;

    if (!await ApiService.instance.hasToken()) {
      if (!mounted) return;

      final loggedUser = await showAuthPrompt(
        context,
        title: l10n?.addToCart ?? 'Add to Cart',
        message: isDe
            ? 'Melden Sie sich an oder erstellen Sie ein Konto, um "$name" in Ihren Warenkorb zu legen.'
            : 'Sign in or create an account to add "$name" to your cart.',
      );

      if (loggedUser == null || !mounted) return;
    }

    setState(() => _adding = true);

    try {
      await ApiService.instance.addToCart(variantId, 1);

      if (!mounted) return;

      final count = CartState.instance.count.value;

      widget.onAddedToCart?.call();

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            backgroundColor: AppTheme.primaryGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            content: Row(
              children: [
                Expanded(
                  child: Text(
                    isDe
                        ? '"$name" wurde dem Warenkorb hinzugefügt ($count Artikel).'
                        : '"$name" added to your cart ($count items).',
                  ),
                ),
                TextButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();

                    AppBottomBar.open(context, 4, widget.user ?? const {});
                  },
                  child: Text(
                    isDe ? 'Warenkorb' : 'View Cart',
                    style: const TextStyle(
                      color: AppTheme.brandGold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    } on ApiException catch (e) {
      if (mounted && e.statusCode != 401) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _adding = false);
      }
    }
  }

  String? _categoryName(ProductData product) {
    String? name(Object? value) {
      if (value is! String) return null;
      final text = value.trim();
      return text.isEmpty || RegExp(r'^\d+$').hasMatch(text) ? null : text;
    }

    final category = product['category'];
    final direct =
        name(product['category_name']) ??
        (category is Map ? name(category['name']) : null);
    if (direct != null) return direct;

    final categories = product['categories'];
    if (categories is List) {
      for (final entry in categories.whereType<Map>()) {
        final label = name(entry['name']);
        if (label != null) return label;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final l10n = AppLocalizations.of(context);
    final locale = l10n?.localeName ?? currentAppLocale;
    final isDe = locale.startsWith('de');
    final isDark = AppTheme.isDark(context);
    final scheme = Theme.of(context).colorScheme;
    final name = product['name'] as String? ?? '';
    final category = _categoryName(product);
    final description = product['short_description'] ?? product['subtitle'];
    final subtitle = description is String ? description.trim() : '';
    final inStock = product['in_stock'] == true;

    final price = (product['price_cents'] as num?)?.toInt();
    final original = (product['original_price_cents'] as num?)?.toInt();
    final savings = (product['discount_cents'] as num?)?.toInt();
    final hasDiscount =
        price != null &&
        price >= 0 &&
        original != null &&
        original > price &&
        (savings == null || savings > 0);
    final discountValue = num.tryParse(
      product['discount_value']?.toString() ?? '',
    );
    final String? discountLabel;
    if (!hasDiscount) {
      discountLabel = null;
    } else if (product['discount_type'] == 'percentage' &&
        discountValue != null &&
        discountValue > 0 &&
        discountValue <= 100) {
      discountLabel = '−${formatPercent(discountValue, locale)}%';
    } else if (product['discount_type'] == 'fixed') {
      discountLabel = '−${formatCents(original - price, locale)}';
    } else {
      discountLabel = isDe ? 'Angebot' : 'Sale';
    }

    final priceLabel = formatCents(price ?? 0, locale);
    final originalLabel = hasDiscount ? formatCents(original, locale) : null;
    final priceColor = Color.lerp(
      AppTheme.brandGold,
      AppTheme.brandGoldLight,
      0.25,
    )!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.constrainWidth(
          widget.width ??
              (constraints.hasBoundedWidth ? constraints.maxWidth : 260),
        );
        final compact = width < 220;
        final inset = compact ? 8.0 : 16.0;
        final radius = BorderRadius.circular(compact ? 16 : 22);
        final nameStyle = TextStyle(
          color: Colors.white,
          fontSize: compact ? 14 : (width < 440 ? 20 : 23),
          height: 1.15,
          fontWeight: FontWeight.w700,
        );
        final textScaler = MediaQuery.textScalerOf(
          context,
        ).clamp(maxScaleFactor: 1.4);
        final nameHeight = (textScaler.scale(nameStyle.fontSize!) * 2.4)
            .ceilToDouble();
        final footerHeight = compact ? 34.0 : 40.0;
        final categoryHeight = category == null ? 0.0 : 19.0;
        final showSubtitle = !compact && subtitle.isNotEmpty;
        final subtitleHeight = showSubtitle ? 21.0 : 0.0;
        final bodyHeight =
            inset * 2 +
            categoryHeight +
            nameHeight +
            subtitleHeight +
            5 +
            footerHeight;
        final preferredHeight = width / (compact ? 1.12 : 1.56) + bodyHeight;
        final height = math.min(preferredHeight, constraints.maxHeight);
        final fittedBodyHeight = math.min(bodyHeight, height);
        final imageHeight = height - fittedBodyHeight;
        final badgeInset = compact ? 7.0 : 12.0;
        final waveHeight = math.min(compact ? 13.0 : 30.0, imageHeight * 0.22);
        final favouriteSize = math.min(
          compact ? 38.0 : 42.0,
          math.max(0.0, math.min(width, imageHeight) - 2 * badgeInset),
        );

        return Align(
          alignment: Alignment.topCenter,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox(
            width: width,
            height: height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.emeraldDark.withValues(
                      alpha: isDark ? 0.18 : 0.11,
                    ),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: _panelTop,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: AppTheme.emeraldDark.withValues(alpha: 0.25),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: imageHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          InkWell(
                            onTap: _openDetail,
                            child: ProductImage(
                              url: product['image_url'] as String?,
                            ),
                          ),
                          if (waveHeight > 0)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: waveHeight,
                              child: const IgnorePointer(
                                child: CustomPaint(painter: _GoldImageWave()),
                              ),
                            ),
                          if (favouriteSize > 0)
                            Positioned(
                              top: badgeInset,
                              right: badgeInset,
                              child: SizedBox.square(
                                dimension: favouriteSize,
                                child: Theme(
                                  data: Theme.of(context).copyWith(
                                    colorScheme: scheme.copyWith(
                                      surface: AppTheme.bgLight,
                                      onSurface: AppTheme.emeraldDark,
                                    ),
                                  ),
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      color: AppTheme.bgLight,
                                      shape: BoxShape.circle,
                                    ),
                                    child: FavouriteButton(
                                      productId: product['id'] as int? ?? 0,
                                      isFavourite:
                                          product['is_favourite'] == true,
                                      overlay: true,
                                      onChanged: (value) =>
                                          product['is_favourite'] = value,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (discountLabel != null &&
                              imageHeight >= 32 &&
                              width > favouriteSize + 3 * badgeInset)
                            Positioned(
                              top: badgeInset,
                              left: badgeInset,
                              right: favouriteSize + 2 * badgeInset,
                              child: _imageBadge(discountLabel, sale: true),
                            ),
                          if (!inStock && imageHeight >= 32)
                            Positioned(
                              bottom: math.min(
                                waveHeight + badgeInset,
                                imageHeight * 0.32,
                              ),
                              left: badgeInset,
                              right: badgeInset,
                              child: _imageBadge(
                                l10n?.outOfStock ??
                                    (isDe ? 'Ausverkauft' : 'Out of stock'),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      height: fittedBodyHeight,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [_panelTop, _panelBottom],
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: width,
                          height: bodyHeight,
                          child: Padding(
                            padding: EdgeInsets.all(inset),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (category != null)
                                  SizedBox(
                                    height: categoryHeight,
                                    child: Align(
                                      alignment: Alignment.topLeft,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: AppTheme.brandGoldLight
                                              .withValues(alpha: 0.13),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          child: Text(
                                            category,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textScaler: textScaler.clamp(
                                              maxScaleFactor: 1.15,
                                            ),
                                            style: TextStyle(
                                              color: AppTheme.brandGoldLight,
                                              fontSize: 10,
                                              height: 1,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                SizedBox(
                                  height: nameHeight,
                                  child: InkWell(
                                    onTap: _openDetail,
                                    child: Text(
                                      name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textScaler: textScaler,
                                      style: nameStyle,
                                    ),
                                  ),
                                ),
                                if (showSubtitle)
                                  SizedBox(
                                    height: subtitleHeight,
                                    child: Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textScaler: textScaler.clamp(
                                        maxScaleFactor: 1.2,
                                      ),
                                      style: const TextStyle(
                                        color: AppTheme.textSecondaryDark,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 5),
                                SizedBox(
                                  height: footerHeight,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Row(
                                            children: [
                                              Text(
                                                priceLabel,
                                                style: TextStyle(
                                                  color: priceColor,
                                                  fontSize: compact ? 16 : 21,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              if (originalLabel != null) ...[
                                                const SizedBox(width: 5),
                                                Text(
                                                  originalLabel,
                                                  style: TextStyle(
                                                    color: AppTheme
                                                        .textSecondaryDark,
                                                    fontSize: compact ? 11 : 13,
                                                    decoration: TextDecoration
                                                        .lineThrough,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (inStock && width >= 56) ...[
                                        const SizedBox(width: 6),
                                        _buildCartButton(
                                          l10n?.addToCart ??
                                              (isDe
                                                  ? 'In den Warenkorb'
                                                  : 'Add to Cart'),
                                          isDe: isDe,
                                          iconOnly: width < 290,
                                          width: width < 290
                                              ? footerHeight
                                              : width * 0.42,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _imageBadge(String label, {bool sale = false}) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: sale ? AppTheme.brandGold : AppTheme.emeraldDark,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              label,
              style: TextStyle(
                color: sale ? AppTheme.textPrimaryLight : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCartButton(
    String label, {
    required bool isDe,
    required bool iconOnly,
    required double width,
  }) {
    final buttonLabel = _adding
        ? (isDe ? 'Wird hinzugefügt…' : 'Adding…')
        : label;
    return SizedBox(
      width: width,
      height: double.infinity,
      child: Tooltip(
        message: buttonLabel,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.brandGoldLight, AppTheme.brandGold],
              ),
            ),
            child: InkWell(
              onTap: _adding ? null : _addToCart,
              child: Center(
                child: _adding
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.emeraldDark,
                        ),
                      )
                    : iconOnly
                    ? const Icon(
                        Icons.add_shopping_cart_outlined,
                        size: 17,
                        color: AppTheme.emeraldDark,
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.add_shopping_cart_outlined,
                                size: 17,
                                color: AppTheme.emeraldDark,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: const TextStyle(
                                  color: AppTheme.emeraldDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GoldImageWave extends CustomPainter {
  const _GoldImageWave();

  Path _edge(Size size, double offset) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(0, h * 0.84 + offset)
      ..cubicTo(
        w * 0.24,
        h * 0.10 + offset,
        w * 0.32,
        h * 0.25 + offset,
        w * 0.49,
        h * 0.64 + offset,
      )
      ..cubicTo(
        w * 0.67,
        h * 1.02 + offset,
        w * 0.82,
        h * 0.01 + offset,
        w,
        h * 0.13 + offset,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      _edge(size, -size.height * 0.17),
      Paint()
        ..shader = const LinearGradient(
          colors: [
            AppTheme.brandGoldDark,
            AppTheme.brandGoldLight,
            AppTheme.brandGold,
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      _edge(size, 0),
      Paint()..color = _CompactProductCardState._panelTop,
    );
  }

  @override
  bool shouldRepaint(covariant _GoldImageWave oldDelegate) => false;
}
