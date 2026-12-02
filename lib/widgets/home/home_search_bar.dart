import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/products_screen.dart';
import '../../theme/app_theme.dart';

class HomeSearchBar extends StatefulWidget {
  final Map<String, dynamic>? user;

  const HomeSearchBar({super.key, required this.user});

  @override
  State<HomeSearchBar> createState() => _HomeSearchBarState();
}

class _HomeSearchBarState extends State<HomeSearchBar> {
  final TextEditingController _controller = TextEditingController();

  void _submitSearch(String query) {
    final clean = query.trim();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProductsScreen(user: widget.user ?? const {}, initialSearch: clean),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppTheme.isDark(context);
    final hint = l10n?.searchWellness ?? 'Search products, wellness...';

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppTheme.emeraldDark,
            AppTheme.emeraldDark,
            Colors.transparent,
            Colors.transparent,
          ],
          stops: [0, 0.42, 0.42, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          decoration: BoxDecoration(
            color: isDark
                ? AppTheme.cardColor(context)
                : AppTheme.customerBackgroundLight,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: AppTheme.goldAccent(context).withValues(alpha: 0.36),
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.emeraldDark.withValues(
                  alpha: isDark ? 0.3 : 0.19,
                ),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 24,
                color: AppTheme.primaryAction(context),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _submitSearch,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary(context),
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: AppTheme.textSecondary(context),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              if (_controller.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  onPressed: () {
                    setState(() => _controller.clear());
                  },
                ),
              Material(
                color: AppTheme.emeraldDark,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _submitSearch(_controller.text),
                  customBorder: const CircleBorder(),
                  child: const SizedBox.square(
                    dimension: 46,
                    child: Icon(
                      Icons.tune_rounded,
                      size: 21,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
