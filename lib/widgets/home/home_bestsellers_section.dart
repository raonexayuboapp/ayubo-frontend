import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../compact_product_card.dart';

typedef ProductData = Map<String, dynamic>;

class HomeBestSellersSection extends StatelessWidget {
  final List<ProductData> products;
  final Map<String, dynamic>? user;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onViewAll;

  const HomeBestSellersSection({
    super.key,
    required this.products,
    required this.user,
    this.loading = false,
    this.error,
    required this.onRetry,
    required this.onViewAll,
  });

  double _cardWidth(double availableWidth) {
    return (availableWidth - 40).clamp(0.0, 560.0).toDouble();
  }

  double _cardHeight(double width) {
    return (width / 1.75) + (width < 340 ? 285 : 245);
  }

  Widget _buildSkeleton(BuildContext context, double width) {
    final isDark = AppTheme.isDark(context);

    final shimmerColor = isDark
        ? const Color(0xFF1B2A20)
        : const Color(0xFFE8ECE8);

    final height = _cardHeight(width);

    return SizedBox(
      height: height,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 2,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (context, index) {
          return SizedBox(
            width: width,
            child: Container(
              decoration: AppTheme.cardDecoration(
                context,
                radius: 28,
                hasBorder: true,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: Container(color: shimmerColor)),
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: width * 0.65,
                            height: 22,
                            decoration: BoxDecoration(
                              color: shimmerColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: width * 0.4,
                            height: 14,
                            decoration: BoxDecoration(
                              color: shimmerColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            width: width * 0.45,
                            height: 40,
                            decoration: BoxDecoration(
                              color: shimmerColor,
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppTheme.isDark(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.cardDecoration(context, radius: 14),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              color: isDark ? AppTheme.brandGoldLight : AppTheme.brandGoldDark,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                error ?? (l10n?.retry ?? 'Could not load bestsellers.'),
                style: AppTheme.captionStyle(context),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primaryAction(context),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
              child: Text(l10n?.retry ?? 'Retry'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (!loading && error == null && products.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n?.bestsellers ?? 'Best Sellers',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.3,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n?.bestsellersSubtitle ??
                          'Customer favorites & organic essentials',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.descriptionStyle(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onViewAll,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n?.viewAll ?? 'View All',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryGreen,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: AppTheme.primaryGreen,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        LayoutBuilder(
          builder: (context, constraints) {
            final width = _cardWidth(constraints.maxWidth);

            if (loading) {
              return _buildSkeleton(context, width);
            }

            if (error != null) {
              return _buildError(context);
            }

            return SizedBox(
              height: _cardHeight(width),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: products.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, index) {
                  return CompactProductCard(
                    product: products[index],
                    user: user,
                    width: width,
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }
}
