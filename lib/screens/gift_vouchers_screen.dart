import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/cart_state.dart';
import '../services/snackbar_service.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/app_header.dart';
import '../widgets/auth_prompt_dialog.dart';
import '../widgets/prompt_dialog.dart';
import 'checkout_screen.dart';
import 'vouchers_screen.dart';

typedef VoucherAmountData = Map<String, dynamic>;

class GiftVouchersScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  const GiftVouchersScreen({super.key, required this.user});

  @override
  State<GiftVouchersScreen> createState() => _GiftVouchersScreenState();
}

class _GiftVouchersScreenState extends State<GiftVouchersScreen> {
  late Map<String, dynamic> _user = widget.user;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _vouchersSectionKey = GlobalKey();

  List<VoucherAmountData> _voucherAmounts = [];

  bool _loading = true;
  String? _error;
  String? _loadedLanguage;

  static const Color _gold = Color(0xFFC39A50);
  static const Color _goldLight = Color(0xFFE5C98F);
  static const Color _ink = Color(0xFF29332E);

  static const List<_VoucherPalette> _palettes = [
    _VoucherPalette(
      background: Color(0xFFF0E7D7),
      foreground: Color(0xFF293D32),
      secondary: Color(0xFF687568),
      accent: Color(0xFFB48B4D),
      ornament: Color(0xFFD8C7A7),
      button: Color(0xFF293D32),
      buttonText: Color(0xFFF5E8C9),
    ),
    _VoucherPalette(
      background: Color(0xFFE9E5D9),
      foreground: Color(0xFF303B32),
      secondary: Color(0xFF718071),
      accent: Color(0xFF9B835C),
      ornament: Color(0xFFC9D0BE),
      button: Color(0xFF586A58),
      buttonText: Colors.white,
    ),
    _VoucherPalette(
      background: Color(0xFFF2E2DD),
      foreground: Color(0xFF493A37),
      secondary: Color(0xFF8B7068),
      accent: Color(0xFFB18470),
      ornament: Color(0xFFDCC1B8),
      button: Color(0xFF634B43),
      buttonText: Colors.white,
    ),
    _VoucherPalette(
      background: Color(0xFFE8E4D5),
      foreground: Color(0xFF303A31),
      secondary: Color(0xFF777B63),
      accent: Color(0xFFAA8B53),
      ornament: Color(0xFFC9C7AD),
      button: Color(0xFF3E5141),
      buttonText: Color(0xFFF5E8C9),
    ),
  ];

  bool get _isDark => AppTheme.isDark(context);

  bool get _isGerman =>
      Localizations.localeOf(context).languageCode.toLowerCase() == 'de';

  Color get _surface => _isDark ? const Color(0xFF1B2520) : Colors.white;

  Color get _primaryText => _isDark ? const Color(0xFFF0F0E9) : _ink;

  Color get _secondaryText => AppTheme.textSecondary(context);

  Color get _accent => _isDark ? _goldLight : _gold;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final language = Localizations.localeOf(context).languageCode.toLowerCase();

    if (_loadedLanguage != language) {
      _loadedLanguage = language;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToVouchers() {
    final ctx = _vouchersSectionKey.currentContext;

    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final amounts = await ApiService.instance.giftVoucherAmounts();

      if (!mounted) return;

      setState(() {
        _voucherAmounts = amounts;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;

        if (_voucherAmounts.isEmpty) {
          _error = e.message;
        }
      });

      if (_voucherAmounts.isNotEmpty) {
        SnackbarService.showMessage(e.message, context: context);
      }
    } catch (_) {
      if (!mounted) return;

      final l10n = AppLocalizations.of(context);

      setState(() {
        _loading = false;

        if (_voucherAmounts.isEmpty) {
          _error = l10n?.voucherLoadError ?? 'Unable to load gift vouchers.';
        }
      });
    }
  }

  Future<bool> _ensureSignedIn(String title, String message) async {
    if (await ApiService.instance.hasToken()) return true;

    if (!mounted) return false;

    final user = await showAuthPrompt(context, title: title, message: message);

    if (user == null || !mounted) return false;

    setState(() => _user = user);

    return true;
  }

  // ---------------------------------------------------------------------------
  // MY WALLET
  // ---------------------------------------------------------------------------

  Future<void> _openMyVouchers() async {
    final l10n = AppLocalizations.of(context);

    if (!await _ensureSignedIn(
      l10n?.myVouchersAuthTitle ?? 'My Vouchers & Wallet',
      l10n?.myVouchersAuthMessage ??
          'Sign in or create an account to view your vouchers and balances.',
    )) {
      return;
    }

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const VouchersScreen()),
    );

    if (mounted) _load();
  }

  // ---------------------------------------------------------------------------
  // CLAIM VOUCHER CODE
  // ---------------------------------------------------------------------------

  Future<void> _claimVoucherCode() async {
    final isDe = _isGerman;

    if (!await _ensureSignedIn(
      isDe ? 'Geschenkgutschein einlösen' : 'Claim Gift Voucher',
      isDe
          ? 'Melden Sie sich an, um einen Gutschein zu Ihrem Wallet hinzuzufügen.'
          : 'Sign in to add a gift voucher to your wallet.',
    )) {
      return;
    }

    if (!mounted) return;

    final result = await showPrompt(
      context,
      title: isDe ? 'Gutscheincode einlösen' : 'Claim a Gift Voucher',
      message: isDe
          ? 'Geben Sie Ihren Gutscheincode ein, um das Guthaben Ihrem Wallet gutzuschreiben.'
          : 'Enter your voucher code to credit the balance to your wallet.',
      confirmLabel: isDe ? 'Gutschein einlösen' : 'Claim Voucher',
      fields: const [
        PromptField(
          key: 'code',
          label: 'Voucher code',
          required: true,
          maxLength: 40,
        ),
      ],
    );

    if (result == null || !mounted) return;

    final code = result['code']?.trim();

    if (code == null || code.isEmpty) return;

    try {
      final claimed = await ApiService.instance.claimVoucher(code);

      if (!mounted) return;

      final balance = (claimed['balance_cents'] as num?)?.toInt() ?? 0;

      SnackbarService.show(
        SnackBar(
          content: Text(
            isDe
                ? 'Gutschein eingelöst! Wallet-Guthaben: ${formatCents(balance)}.'
                : 'Voucher claimed! Wallet balance: ${formatCents(balance)}.',
          ),
          backgroundColor: const Color(0xFF293D32),
          behavior: SnackBarBehavior.floating,
        ),
        context: context,
      );
    } on ApiException catch (e) {
      if (!mounted) return;

      SnackbarService.show(
        SnackBar(
          content: Text(
            e.fieldErrors.isNotEmpty
                ? e.fieldErrors.values.join('\n')
                : e.message,
          ),
          behavior: SnackBarBehavior.floating,
        ),
        context: context,
      );
    } catch (_) {
      if (!mounted) return;

      SnackbarService.show(
        SnackBar(
          content: Text(
            isDe
                ? 'Der Gutschein konnte nicht eingelöst werden. Bitte versuchen Sie es erneut.'
                : 'Unable to claim the voucher. Please try again.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
        context: context,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // PURCHASE GIFT VOUCHERS
  // ---------------------------------------------------------------------------

  Future<void> _buyVoucher(VoucherAmountData amount, int quantity) async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;

    final priceCents = (amount['price_cents'] as num?)?.toInt();
    final variantId = (amount['variant_id'] as num?)?.toInt();

    final name =
        amount['name'] as String? ?? (l10n?.giftVoucher ?? 'Gift voucher');

    if (variantId == null || priceCents == null) {
      SnackbarService.showMessage(
        l10n?.voucherUnavailable ??
            'Voucher denomination is currently unavailable.',
        context: context,
      );
      return;
    }

    if (!await _ensureSignedIn(
      l10n?.purchaseGiftVoucherTitle ?? 'Purchase Gift Voucher',
      l10n?.purchaseGiftVoucherMessage(name) ??
          'Sign in or create an account to purchase the $name.',
    )) {
      return;
    }

    try {
      await ApiService.instance.addGiftVouchersToCart(variantId, quantity);

      CartState.instance.refresh();

      if (!mounted) return;

      final formattedPrice = formatCents(priceCents, locale);

      _showCartSnack(
        l10n?.voucherAddedToCartMessage(quantity, formattedPrice) ??
            'Added $quantity × $formattedPrice voucher.',
        l10n?.checkout ?? 'Checkout',
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => CheckoutScreen(user: _user)),
        ),
      );
    } on ApiException catch (e) {
      if (mounted && e.statusCode != 401) {
        SnackbarService.showMessage(
          e.fieldErrors.isNotEmpty
              ? e.fieldErrors.values.join('\n')
              : e.message,
          context: context,
        );
      }
    }
  }

  void _showCartSnack(String text, String actionLabel, VoidCallback onAction) {
    SnackbarService.show(
      SnackBar(
        duration: const Duration(seconds: 4),
        backgroundColor: const Color(0xFF293D32),
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            Expanded(
              child: Text(text, style: const TextStyle(color: Colors.white)),
            ),
            TextButton(
              onPressed: () {
                SnackbarService.dismissAll(context: context);
                onAction();
              },
              child: Text(
                actionLabel,
                style: const TextStyle(
                  color: _goldLight,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
      context: context,
    );
  }

  void _showBuyVoucherSheet(VoucherAmountData amount) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _VoucherPurchaseSheet(
        amount: amount,
        onConfirm: (quantity) {
          Navigator.pop(ctx);
          _buyVoucher(amount, quantity);
        },
      ),
    );
  }

  Widget _sectionHeading(
    BuildContext context,
    String title, {
    String? subtitle,
    IconData? icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 19, color: _accent),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.55,
                  color: _primaryText,
                ),
              ),
            ),
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: _secondaryText,
            ),
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // HERO
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // RESPONSIVE HERO
  // ---------------------------------------------------------------------------

  Widget _buildHeroSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;

        final isNarrow = screenWidth < 380;
        final isVeryNarrow = screenWidth < 340;

        final horizontalPadding = isNarrow ? 17.0 : 22.0;
        final titleSize = isVeryNarrow ? 21.0 : (isNarrow ? 22.0 : 23.0);

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 14, 16, 23),
          constraints: const BoxConstraints(minHeight: 250),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(23),
            image: const DecorationImage(
              image: AssetImage('assets/images/harmonie_set_for_her.webp'),
              fit: BoxFit.cover,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.13),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        const Color(0xFF17251E).withValues(alpha: 0.76),
                        const Color(0xFF17251E).withValues(alpha: 0.58),
                        const Color(0xFF17251E).withValues(alpha: 0.12),
                      ],
                      stops: const [0, 0.67, 1],
                    ),
                  ),
                ),
              ),

              Positioned(
                right: -35,
                bottom: -45,
                child: Container(
                  width: 165,
                  height: 165,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _goldLight.withValues(alpha: 0.23),
                      width: 1,
                    ),
                  ),
                ),
              ),

              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 25,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: isVeryNarrow ? 0.94 : 0.88,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Category label
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _gold.withValues(alpha: 0.19),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: _goldLight.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.card_giftcard_rounded,
                                color: _goldLight,
                                size: 14,
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  (l10n?.giftVouchers ?? 'GIFT VOUCHERS')
                                      .toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _goldLight,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 17),

                        // Hero heading
                        Text(
                          l10n?.giftVoucherHeroTitle ??
                              'A Thoughtful Gift for Every Occasion',
                          softWrap: true,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: titleSize,
                            height: 1.17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.65,
                          ),
                        ),

                        const SizedBox(height: 11),

                        // Description
                        Text(
                          l10n?.giftVoucherHeroBody ??
                              'Let your loved ones discover the joy of natural wellness.',
                          softWrap: true,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: isNarrow ? 11.5 : 12,
                            height: 1.5,
                          ),
                        ),

                        const SizedBox(height: 19),

                        // Responsive CTA button
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: double.infinity,
                            minHeight: 43,
                          ),
                          child: ElevatedButton(
                            onPressed: _scrollToVouchers,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _goldLight,
                              foregroundColor: const Color(0xFF29332E),
                              elevation: 0,
                              padding: EdgeInsets.symmetric(
                                horizontal: isNarrow ? 12 : 15,
                                vertical: 11,
                              ),
                              minimumSize: const Size(0, 43),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    l10n?.exploreGiftVouchers ??
                                        'Explore Vouchers',
                                    maxLines: 2,
                                    softWrap: true,
                                    style: TextStyle(
                                      fontSize: isNarrow ? 10.5 : 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 15,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // QUICK ACTION CARDS: MY WALLET + CLAIM CODE
  // ---------------------------------------------------------------------------

  Widget _buildQuickActionsSection(BuildContext context) {
    final isDe = _isGerman;
    final isDark = _isDark;

    Widget actionCard({
      required IconData icon,
      required String title,
      required String description,
      required String actionLabel,
      required VoidCallback onTap,
      required bool featured,
    }) {
      final background = featured
          ? (isDark ? const Color(0xFF293A2E) : const Color(0xFFECE5D5))
          : _surface;

      final iconColor = isDark ? _goldLight : const Color(0xFF927344);

      return Material(
        color: background,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            constraints: const BoxConstraints(minHeight: 158),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: featured
                    ? _gold.withValues(alpha: 0.58)
                    : AppTheme.borderColor(context),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.10 : 0.025),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.17),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: iconColor, size: 21),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_outward_rounded,
                      color: _secondaryText,
                      size: 17,
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _primaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _secondaryText,
                    fontSize: 10.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  actionLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? _goldLight : const Color(0xFF927344),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context,
            isDe ? 'Ihr Gutschein-Konto' : 'Your Voucher Account',
            subtitle: isDe
                ? 'Verwalten Sie Ihr Guthaben oder lösen Sie einen Gutscheincode ein.'
                : 'Manage your wallet or add a gift voucher using a code.',
            icon: Icons.account_balance_wallet_outlined,
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = (constraints.maxWidth - 11) / 2;

              return Wrap(
                spacing: 11,
                runSpacing: 11,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: actionCard(
                      icon: Icons.account_balance_wallet_outlined,
                      title: isDe ? 'Mein Wallet' : 'My Wallet',
                      description: isDe
                          ? 'Sehen Sie Ihre Gutscheine und verfügbaren Guthaben.'
                          : 'View your vouchers and available wallet balances.',
                      actionLabel: isDe ? 'Wallet öffnen' : 'Open My Wallet',
                      onTap: _openMyVouchers,
                      featured: true,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: actionCard(
                      icon: Icons.redeem_rounded,
                      title: isDe ? 'Code einlösen' : 'Claim Code',
                      description: isDe
                          ? 'Fügen Sie einen Geschenkgutschein mit Ihrem Gutscheincode hinzu.'
                          : 'Add a gift voucher to your wallet using its code.',
                      actionLabel: isDe
                          ? 'Code eingeben'
                          : 'Enter Voucher Code',
                      onTap: _claimVoucherCode,
                      featured: false,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // VOUCHER DENOMINATIONS
  // ---------------------------------------------------------------------------

  Widget _buildDenominationsSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Padding(
      key: _vouchersSectionKey,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context,
            l10n?.chooseGiftVoucherTitle ?? 'Choose Your Gift Voucher',
            subtitle:
                l10n?.chooseGiftVoucherDesc ??
                'Select a voucher amount suitable for your recipient.',
            icon: Icons.card_giftcard_rounded,
          ),
          const SizedBox(height: 19),
          if (_voucherAmounts.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: AppTheme.borderColor(context)),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.card_giftcard_outlined,
                    size: 40,
                    color: _secondaryText,
                  ),
                  const SizedBox(height: 11),
                  Text(
                    l10n?.noVoucherAmounts ??
                        'No voucher denominations available.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: _secondaryText),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < _voucherAmounts.length; i++) ...[
                  _buildVoucherCard(context, _voucherAmounts[i], i),
                  if (i != _voucherAmounts.length - 1)
                    const SizedBox(height: 13),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildVoucherCard(
    BuildContext context,
    VoucherAmountData amount,
    int index,
  ) {
    final locale = Localizations.localeOf(context).languageCode;
    final l10n = AppLocalizations.of(context);

    final priceCents = (amount['price_cents'] as num?)?.toInt();

    final name =
        amount['name'] as String? ?? (l10n?.giftVoucher ?? 'Gift Voucher');

    final palette = _palettes[index % _palettes.length];

    return Container(
      key: amount['variant_id'] != null ? ValueKey(amount['variant_id']) : null,
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 164),
      decoration: BoxDecoration(
        color: _isDark
            ? Color.lerp(palette.background, const Color(0xFF18221C), 0.84)
            : palette.background,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: _isDark
              ? _gold.withValues(alpha: 0.28)
              : palette.accent.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: _isDark ? 0.14 : 0.045),
            blurRadius: 13,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showBuyVoucherSheet(amount),
          child: Stack(
            children: [
              Positioned(
                right: -22,
                top: -37,
                child: Container(
                  width: 155,
                  height: 155,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: palette.accent.withValues(alpha: 0.20),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -5,
                top: 10,
                child: Icon(
                  Icons.spa_rounded,
                  size: 108,
                  color: palette.accent.withValues(alpha: 0.11),
                ),
              ),
              Positioned(
                right: 25,
                bottom: -40,
                child: Icon(
                  Icons.local_florist_rounded,
                  size: 100,
                  color: palette.accent.withValues(alpha: 0.10),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(19, 17, 17, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 13,
                                color: _isDark ? _goldLight : palette.accent,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'AYUBO ORGANICS',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _isDark
                                        ? _goldLight
                                        : palette.secondary,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n?.giftVoucher ?? 'GIFT VOUCHER',
                            style: TextStyle(
                              color: _isDark
                                  ? const Color(0xFFE8E5D9)
                                  : palette.secondary,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              priceCents != null
                                  ? formatCents(priceCents, locale)
                                  : '—',
                              style: TextStyle(
                                color: _isDark
                                    ? Colors.white
                                    : palette.foreground,
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _isDark
                                  ? Colors.white70
                                  : palette.secondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 13),
                          SizedBox(
                            height: 36,
                            child: ElevatedButton(
                              onPressed: () => _showBuyVoucherSheet(amount),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isDark
                                    ? _gold
                                    : palette.button,
                                foregroundColor: _isDark
                                    ? _ink
                                    : palette.buttonText,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    l10n?.selectVoucher ?? 'Select Voucher',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 14,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 94,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(
                                alpha: _isDark ? 0.17 : 0.13,
                              ),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.accent.withValues(alpha: 0.30),
                              ),
                            ),
                            child: Icon(
                              index.isEven
                                  ? Icons.spa_rounded
                                  : Icons.card_giftcard_rounded,
                              size: 33,
                              color: _isDark ? _goldLight : palette.accent,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'A GIFT OF WELLNESS',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _isDark
                                  ? Colors.white60
                                  : palette.secondary,
                              fontSize: 7,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HOW IT WORKS
  // ---------------------------------------------------------------------------

  Widget _buildHowItWorksSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final steps = [
      (
        Icons.touch_app_outlined,
        l10n?.howItWorksStep1Title ?? 'Choose a Voucher',
        l10n?.howItWorksStep1Desc ?? 'Select the gift voucher amount you want.',
      ),
      (
        Icons.shopping_cart_outlined,
        l10n?.howItWorksStep2Title ?? 'Add to Cart',
        l10n?.howItWorksStep2Desc ??
            'Add your selected voucher to your shopping cart.',
      ),
      (
        Icons.check_circle_outline_rounded,
        l10n?.howItWorksStep3Title ?? 'Complete Your Purchase',
        l10n?.howItWorksStep3Desc ??
            'Proceed through the existing checkout process.',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context,
            l10n?.howItWorksTitle ?? 'How It Works',
            subtitle: 'A simple way to share something special.',
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              children: [
                for (int i = 0; i < steps.length; i++) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 39,
                        height: 39,
                        decoration: BoxDecoration(
                          color: const Color(0xFFECE6D8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          steps[i].$1,
                          color: const Color(0xFF826B45),
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              steps[i].$2,
                              style: TextStyle(
                                color: _primaryText,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              steps[i].$3,
                              style: TextStyle(
                                color: _secondaryText,
                                fontSize: 11.5,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (i != steps.length - 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Divider(
                        height: 1,
                        color: AppTheme.borderColor(context),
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

  // ---------------------------------------------------------------------------
  // BENEFITS
  // ---------------------------------------------------------------------------

  Widget _buildBenefitsSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final benefits = [
      (
        Icons.favorite_border_rounded,
        l10n?.whyAyuboBenefit1 ?? 'A thoughtful gift for wellness lovers',
      ),
      (
        Icons.tune_rounded,
        l10n?.whyAyuboBenefit2 ?? 'Flexible voucher amounts',
      ),
      (
        Icons.eco_outlined,
        l10n?.whyAyuboBenefit3 ?? 'A convenient way to share natural products',
      ),
      (
        Icons.shopping_bag_outlined,
        l10n?.whyAyuboBenefit4 ?? 'A simple purchasing experience',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context,
            l10n?.whyAyuboVoucherTitle ?? 'Why Choose an Ayubo Gift Voucher?',
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              children: [
                for (int i = 0; i < benefits.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 35,
                          height: 35,
                          decoration: BoxDecoration(
                            color: const Color(0xFFECE6D8),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            benefits[i].$1,
                            color: const Color(0xFF826B45),
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            benefits[i].$2,
                            style: TextStyle(
                              color: _primaryText,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF9A845D),
                          size: 17,
                        ),
                      ],
                    ),
                  ),
                  if (i != benefits.length - 1)
                    Divider(height: 1, color: AppTheme.borderColor(context)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CLOSING SECTION
  // ---------------------------------------------------------------------------

  Widget _buildClosingSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: _isDark ? const Color(0xFF222E26) : const Color(0xFFEDE8DB),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: _gold.withValues(alpha: 0.38)),
        ),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: Color(0xFFE0D3B9),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.spa_rounded,
                size: 24,
                color: Color(0xFF826B45),
              ),
            ),
            const SizedBox(height: 13),
            Text(
              l10n?.giftVoucherClosingTitle ??
                  "Make someone's day a little more natural.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryText,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              'Give the freedom to choose something they truly love.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _secondaryText,
                fontSize: 11.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 17),
            OutlinedButton.icon(
              onPressed: _scrollToVouchers,
              icon: const Icon(Icons.arrow_upward_rounded, size: 15),
              label: Text(
                l10n?.exploreGiftVouchers ?? 'Explore Gift Vouchers',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _isDark ? _goldLight : _ink,
                side: BorderSide(color: _gold.withValues(alpha: 0.7)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MAIN BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    Widget body;

    if (_loading && _voucherAmounts.isEmpty) {
      body = Center(
        child: CircularProgressIndicator(color: _accent, strokeWidth: 2.5),
      );
    } else if (_error != null && _voucherAmounts.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.card_giftcard_outlined, size: 46, color: _accent),
              const SizedBox(height: 14),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: _primaryText, fontSize: 13),
              ),
              const SizedBox(height: 17),
              ElevatedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(l10n?.retry ?? 'Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF293D32),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        color: _accent,
        backgroundColor: _surface,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            _buildHeroSection(context),
            _buildQuickActionsSection(context),
            _buildDenominationsSection(context),
            _buildHowItWorksSection(context),
            _buildBenefitsSection(context),
            _buildClosingSection(context),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.customerBackground(context),
      appBar: AppHeader(
        title: l10n?.giftVouchers ?? 'Gift Vouchers',
        subtitle:
            l10n?.giftVouchersSubtitle ?? 'Share the gift of natural wellness.',
        user: _user,
        showBackButton: Navigator.canPop(context),
        onProfileClosed: _load,
      ),
      body: body,
      bottomNavigationBar: AppBottomBar(currentIndex: 3, user: _user),
    );
  }
}

// =============================================================================
// VOUCHER CARD PALETTE
// =============================================================================

class _VoucherPalette {
  final Color background;
  final Color foreground;
  final Color secondary;
  final Color accent;
  final Color ornament;
  final Color button;
  final Color buttonText;

  const _VoucherPalette({
    required this.background,
    required this.foreground,
    required this.secondary,
    required this.accent,
    required this.ornament,
    required this.button,
    required this.buttonText,
  });
}

// =============================================================================
// VOUCHER PURCHASE BOTTOM SHEET
// =============================================================================

class _VoucherPurchaseSheet extends StatefulWidget {
  final VoucherAmountData amount;
  final ValueChanged<int> onConfirm;

  const _VoucherPurchaseSheet({required this.amount, required this.onConfirm});

  @override
  State<_VoucherPurchaseSheet> createState() => _VoucherPurchaseSheetState();
}

class _VoucherPurchaseSheetState extends State<_VoucherPurchaseSheet> {
  static const int _max = 10;

  static const Color _gold = Color(0xFFC39A50);
  static const Color _ink = Color(0xFF29332E);

  int _quantity = 1;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final l10n = AppLocalizations.of(context);

    final priceCents = (widget.amount['price_cents'] as num?)?.toInt() ?? 0;

    final totalCents = priceCents * _quantity;

    final name =
        widget.amount['name'] as String? ??
        (l10n?.giftVoucher ?? 'Gift Voucher');

    final surface = isDark ? const Color(0xFF1B2520) : Colors.white;

    final primaryText = isDark ? const Color(0xFFF0F0E9) : _ink;

    final secondaryText = AppTheme.textSecondary(context);

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        13,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: _gold.withValues(alpha: 0.55), width: 1.3),
        ),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.card_giftcard_rounded,
                    color: _gold,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          color: primaryText,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatCents(priceCents, locale)} · ${l10n?.giftVoucher ?? 'Gift Voucher'}',
                        style: TextStyle(color: secondaryText, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF222E26)
                    : const Color(0xFFF7F6F1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n?.quantity ?? 'Quantity',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n?.maxVouchersNote(_max) ?? 'Max $_max per order',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _quantityButton(
                    icon: Icons.remove_rounded,
                    enabled: _quantity > 1,
                    onTap: () {
                      if (_quantity > 1) {
                        setState(() => _quantity--);
                      }
                    },
                  ),
                  SizedBox(
                    width: 39,
                    child: Center(
                      child: Text(
                        '$_quantity',
                        style: TextStyle(
                          color: primaryText,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  _quantityButton(
                    icon: Icons.add_rounded,
                    enabled: _quantity < _max,
                    onTap: () {
                      if (_quantity < _max) {
                        setState(() => _quantity++);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 19),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n?.total ?? 'Total',
                  style: TextStyle(
                    color: secondaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  formatCents(totalCents, locale),
                  style: TextStyle(
                    color: primaryText,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 49,
              child: ElevatedButton(
                onPressed: () => widget.onConfirm(_quantity),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF293D32),
                  foregroundColor: const Color(0xFFE5C98F),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shopping_bag_outlined, size: 18),
                    const SizedBox(width: 9),
                    Text(
                      '${l10n?.addToCart ?? 'Add to Cart'} · ${formatCents(totalCents, locale)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
          ],
        ),
      ),
    );
  }

  Widget _quantityButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: enabled
          ? _gold.withValues(alpha: 0.13)
          : Colors.grey.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(9),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(
            icon,
            size: 18,
            color: enabled ? _gold : Colors.grey.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}
