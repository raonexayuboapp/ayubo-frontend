import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/cart_state.dart';
import '../theme/app_theme.dart';
import '../utils/membership_status.dart';
import '../utils/membership_style.dart';
import '../utils/money.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/app_header.dart';
import '../widgets/auth_prompt_dialog.dart';
import '../widgets/benefit_line.dart';
import 'gift_vouchers_screen.dart';
import 'loyalty_screen.dart';
import 'membership_plan_screen.dart';
import 'vouchers_screen.dart';

typedef PlanData = Map<String, dynamic>;
typedef MembershipData = Map<String, dynamic>;

class FamilyScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final int initialSection;

  const FamilyScreen({super.key, required this.user, this.initialSection = 0});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  static const int _previewCount = 3;

  static const Color _ink = Color(0xFF292C25);
  static const Color _mutedInk = Color(0xFF77786F);
  static const Color _cream = Color(0xFFF7F4EC);
  static const Color _paper = Color(0xFFFFFEFA);
  static const Color _gold = Color(0xFFC5A46D);
  static const Color _deepGold = Color(0xFF9B7946);
  static const Color _forest = Color(0xFF243D30);

  late Map<String, dynamic> _user = widget.user;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _plansKey = GlobalKey();

  Map<String, dynamic>? _data;

  bool _loading = true;
  String? _error;
  String? _loadedLanguage;

  // ---------------------------------------------------------------------------
  // DATA HELPERS
  // ---------------------------------------------------------------------------

  Map<String, dynamic>? _toStringMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return null;
  }

  List<PlanData> get _plans {
    final rawPlans = _data?['plans'];

    if (rawPlans is! List) return const [];

    return rawPlans
        .map(_toStringMap)
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  MembershipData? get _membership => _toStringMap(_data?['membership']);

  String? get _membershipStatus =>
      (_membership?['status'] ?? '').toString().trim().toLowerCase();

  bool get _isActiveMember => _membershipStatus == 'active';

  bool get _canReactivateMembership => _membershipStatus == 'inactive';

  bool get _isGerman =>
      AppLocalizations.of(context)?.localeName.startsWith('de') ?? false;

  int? _asInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  String _membershipStatusLabel(bool isDe) {
    switch (_membershipStatus) {
      case 'active':
        return isDe ? 'AKTIV' : 'ACTIVE';
      case 'inactive':
        return isDe ? 'INAKTIV' : 'INACTIVE';
      case 'paused':
        return isDe ? 'PAUSIERT' : 'PAUSED';
      case 'cancelled':
        return isDe ? 'GEKÜNDIGT' : 'CANCELLED';
      case 'expired':
        return isDe ? 'ABGELAUFEN' : 'EXPIRED';
      default:
        return isDe ? 'STATUS PRÜFEN' : 'STATUS UNAVAILABLE';
    }
  }

  String _membershipStatusDescription(bool isDe) {
    switch (_membershipStatus) {
      case 'active':
        return isDe
            ? 'Ihre Mitgliedschaft ist aktiv. Ihr verfügbares Einkaufsguthaben kann beim Checkout verwendet werden.'
            : 'Your membership is active. Available shopping credit can be used at checkout.';
      case 'inactive':
        return isDe
            ? 'Ihr Einkaufsguthaben ist aufgebraucht. Sie können Ihre bisherige Mitgliedschaft erneut erwerben.'
            : 'Your shopping credit has been exhausted. You can purchase your previous membership plan again.';
      case 'paused':
        return isDe
            ? 'Ihre Mitgliedschaft ist pausiert. Währenddessen können Sie keine neue Mitgliedschaft erwerben.'
            : 'Your membership is paused. You cannot purchase another membership while it is paused.';
      case 'cancelled':
        return isDe
            ? 'Ihre Mitgliedschaft wurde gekündigt. Für weitere Hilfe wenden Sie sich bitte an den Support.'
            : 'Your membership has been cancelled. Please contact support if you need assistance.';
      case 'expired':
        return isDe
            ? 'Ihre Mitgliedschaft ist abgelaufen. Sie können eine neue Mitgliedschaft wählen.'
            : 'Your membership has expired. You can choose a new membership.';
      default:
        return isDe
            ? 'Der Mitgliedschaftsstatus konnte nicht bestätigt werden.'
            : 'Your membership status could not be verified.';
    }
  }

  // ---------------------------------------------------------------------------
  // LIFECYCLE
  // ---------------------------------------------------------------------------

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

  // ---------------------------------------------------------------------------
  // DATA LOADING
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await ApiService.instance.membershipPlans().catchError(
        (_) => <String, dynamic>{'plans': <dynamic>[], 'membership': null},
      );

      if (!mounted) return;

      setState(() {
        _data = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;

        if (_data == null) {
          _error = e.statusCode == 401
              ? 'Unable to load Ayubo Family data.'
              : e.message;
        }
      });

      if (_data != null && e.statusCode != 401) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Unable to connect. Swipe down to retry.';
      });
    }
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;

    if (ctx == null) return;

    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
  }

  // ---------------------------------------------------------------------------
  // AUTHENTICATION
  // ---------------------------------------------------------------------------

  Future<bool> _ensureSignedIn(String title, String message) async {
    if (await ApiService.instance.hasToken()) return true;

    if (!mounted) return false;

    final user = await showAuthPrompt(context, title: title, message: message);

    if (user == null || !mounted) return false;

    setState(() => _user = user);

    return true;
  }

  // ---------------------------------------------------------------------------
  // MEMBERSHIP ACTIONS
  // ---------------------------------------------------------------------------

  Future<void> _openPlan(PlanData plan, Color accent) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MembershipPlanScreen(
          plan: plan,
          membership: _membership,
          user: _user,
          accent: accent,
        ),
      ),
    );

    if (mounted) _load();
  }

  Future<void> _quickJoin(PlanData plan) async {
    final blocked = joinBlockedMessage(_membership);

    if (blocked != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(blocked)));
      return;
    }

    final planId = _asInt(plan['id']);
    final variantId = _asInt(plan['variant_id']);

    if (planId == null && variantId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This membership plan cannot be ordered online.'),
        ),
      );
      return;
    }

    if (!await _ensureSignedIn(
      'Join Ayubo Family',
      'Sign in or create an account to join the ${plan['name']} membership plan.',
    )) {
      return;
    }

    try {
      if (planId != null) {
        await ApiService.instance.purchaseMembership(planId);
      } else {
        await ApiService.instance.addToCart(variantId!, 1);
      }

      if (!mounted) return;

      CartState.instance.refresh();

      _showCartSnack(
        '"${plan['name']}" added to your cart.',
        'View Cart',
        () => AppBottomBar.open(context, 4, _user),
      );
    } on ApiException catch (e) {
      if (mounted && e.statusCode == 409) {
        _load();
        CartState.instance.refresh();
      }

      if (mounted && e.statusCode != 401) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// Adds the customer's previous membership plan to the cart.
  ///
  /// Membership activation and shopping-credit issuance remain controlled
  /// by the backend after successful payment.
  Future<void> _reactivateMembership() async {
    final membership = _membership;

    if (membership == null || !_canReactivateMembership) return;

    final nestedPlan = _toStringMap(membership['plan']);

    final planId = _asInt(membership['plan_id']) ?? _asInt(nestedPlan?['id']);

    if (planId == null) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Your previous membership plan could not be identified. Please contact support.',
          ),
        ),
      );

      return;
    }

    PlanData? previousPlan;

    for (final candidate in _plans) {
      if (_asInt(candidate['id']) == planId) {
        previousPlan = candidate;
        break;
      }
    }

    final planToPurchase =
        previousPlan ??
        <String, dynamic>{
          'id': planId,
          'name':
              membership['plan_name'] ?? nestedPlan?['name'] ?? 'Membership',
        };

    await _quickJoin(planToPurchase);
  }

  void _showCartSnack(String text, String actionLabel, VoidCallback onAction) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          backgroundColor: AppTheme.primaryGreen,
          behavior: SnackBarBehavior.floating,
          content: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  onAction();
                },
                child: Text(
                  actionLabel,
                  maxLines: 1,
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
  }

  // ---------------------------------------------------------------------------
  // VOUCHER AND LOYALTY ACTIONS
  // ---------------------------------------------------------------------------

  Future<void> _openMyVouchers() async {
    if (!await _ensureSignedIn(
      'My Vouchers & Credit',
      'Sign in to view your vouchers and shopping credit balance.',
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

  Future<void> _openLoyalty() async {
    if (!await _ensureSignedIn(
      'Ayubo Loyalty Rewards',
      'Sign in to view your loyalty points balance and reward tiers.',
    )) {
      return;
    }

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoyaltyScreen()),
    );
  }

  Future<void> _openGiftVouchers() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GiftVouchersScreen(user: _user)),
    );

    if (mounted) _load();
  }

  // ---------------------------------------------------------------------------
  // THEME HELPERS
  // ---------------------------------------------------------------------------

  Color _surface(BuildContext context) {
    return AppTheme.isDark(context) ? const Color(0xFF19231D) : _paper;
  }

  Color _pageBackground(BuildContext context) {
    return AppTheme.isDark(context) ? const Color(0xFF101812) : _cream;
  }

  Color _primaryText(BuildContext context) {
    return AppTheme.isDark(context) ? const Color(0xFFF3F0E8) : _ink;
  }

  Color _secondaryText(BuildContext context) {
    return AppTheme.isDark(context) ? const Color(0xFFB7B9AF) : _mutedInk;
  }

  Color _border(BuildContext context) {
    return AppTheme.isDark(context)
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFFE8E1D4);
  }

  Widget _goldLine({double width = 38}) {
    return Container(
      width: width,
      height: 2,
      decoration: BoxDecoration(
        color: _gold,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  Widget _sectionHeading(
    BuildContext context, {
    required String eyebrow,
    required String title,
    String? description,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            eyebrow.toUpperCase(),
            style: const TextStyle(
              color: _deepGold,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: TextStyle(
              color: _primaryText(context),
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          if (description != null) ...[
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(
                color: _secondaryText(context),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. HERO / MEMBER STATUS
  // ---------------------------------------------------------------------------

  Widget _buildHeroSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDe = _isGerman;

    final membership = _membership;

    if (membership != null) {
      final membershipPlan = _toStringMap(membership['plan']) ?? {};

      final membershipPlanId =
          _asInt(membership['plan_id']) ?? _asInt(membershipPlan['id']);

      String? localizedPlanName;

      for (final candidate in _plans) {
        if (_asInt(candidate['id']) == membershipPlanId) {
          localizedPlanName = candidate['name']?.toString().trim();
          break;
        }
      }

      final fallbackPlanName =
          membership['plan_name']?.toString() ??
          membershipPlan['name']?.toString() ??
          'Ayubo Family Member';

      final planName = localizedPlanName?.isNotEmpty == true
          ? localizedPlanName!
          : fallbackPlanName;

      final cardNo =
          membership['member_number']?.toString() ??
          membership['card_number']?.toString() ??
          'AYU-MEMBER';

      final creditCents = _asInt(membership['credit_cents']) ?? 0;

      final discount =
          _asDouble(membership['discount_percent']) ??
          _asDouble(membershipPlan['discount_percent']) ??
          0.0;

      final displayDiscount = _isActiveMember ? discount : 0.0;

      return Container(
        margin: const EdgeInsets.fromLTRB(16, 14, 16, 18),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: _gold.withValues(alpha: 0.65), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.13),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
          image: const DecorationImage(
            image: AssetImage('assets/images/tea plantation.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 19, 20, 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF172C21).withValues(alpha: 0.94),
                const Color(0xFF263C2D).withValues(alpha: 0.91),
                const Color(0xFF17251C).withValues(alpha: 0.96),
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _gold.withValues(alpha: 0.55)),
                    ),
                    child: const Icon(
                      Icons.spa_rounded,
                      color: _gold,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'AYUBO FAMILY',
                          style: TextStyle(
                            color: _gold,
                            fontSize: 9,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          planName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _gold.withValues(alpha: 0.8)),
                      ),
                      child: Text(
                        _membershipStatusLabel(isDe),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFE8CC97),
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Text(
                _membershipStatusDescription(isDe),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 19),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.075),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.13),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isDe ? 'EINKAUFSGUTHABEN' : 'SHOPPING CREDIT',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 8,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              formatCents(creditCents),
                              style: const TextStyle(
                                color: Color(0xFFE8CC97),
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 42, color: Colors.white24),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isDe ? 'MITGLIEDERRABATT' : 'MEMBER DISCOUNT',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 8,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            displayDiscount > 0
                                ? '${displayDiscount.toStringAsFixed(0)}% OFF'
                                : '—',
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    Icons.credit_card_rounded,
                    color: Colors.white54,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'CARD #$cardNo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 9,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _openMyVouchers,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFE8CC97),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 5,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isDe ? 'Wallet öffnen' : 'Open Wallet',
                          style: const TextStyle(
                            color: Color(0xFFE8CC97),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: Color(0xFFE8CC97),
                          size: 15,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_canReactivateMembership) ...[
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _reactivateMembership,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(
                      isDe
                          ? 'Mitgliedschaft reaktivieren'
                          : 'Reactivate Membership',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: const Color(0xFF243D30),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    // Guest / non-member hero.
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: _gold.withValues(alpha: 0.6), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
        image: const DecorationImage(
          image: AssetImage('assets/images/tea plantation.jpg'),
          fit: BoxFit.cover,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF15291E).withValues(alpha: 0.52),
                    const Color(0xFF14271D).withValues(alpha: 0.96),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(21, 19, 21, 19),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Image.asset(
                      'assets/images/Ayubo_logo.png',
                      height: 30,
                      width: 30,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text(
                        'AYUBO ORGANICS',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          letterSpacing: 1.7,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.18),
                          border: Border.all(
                            color: _gold.withValues(alpha: 0.65),
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isDe ? 'MITGLIEDERCLUB' : 'MEMBERS CLUB',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFE8CC97),
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 27),
                _goldLine(width: 34),
                const SizedBox(height: 12),
                Text(
                  isDe
                      ? 'Natürlich besser leben.'
                      : 'A more natural way to live.',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isDe
                      ? 'Entdecken Sie Einkaufsguthaben und besondere Vorteile mit Ayubo Family.'
                      : 'Discover shopping credit and thoughtful privileges with Ayubo Family.',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 19),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _scrollTo(_plansKey),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: const Color(0xFF263D30),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 7,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: Text(
                          isDe ? 'Pläne entdecken' : 'Explore Plans',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _openGiftVouchers,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFD7BD8D)),
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 7,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: Text(
                          l10n?.navGiftVouchers ??
                              (isDe ? 'Gutscheine' : 'Gift Vouchers'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. WALLET / LOYALTY ACTIONS
  // ---------------------------------------------------------------------------

  Widget _buildQuickActionStrip(BuildContext context) {
    final isDe = _isGerman;
    final isDark = AppTheme.isDark(context);

    Widget actionCard({
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
      bool featured = false,
    }) {
      return Material(
        color: featured
            ? (isDark ? const Color(0xFF293A2E) : const Color(0xFFECE5D5))
            : _surface(context),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            constraints: const BoxConstraints(minHeight: 140),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: featured
                    ? _gold.withValues(alpha: 0.65)
                    : _border(context),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.17),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: isDark ? const Color(0xFFE4C48F) : _deepGold,
                  ),
                ),
                const SizedBox(height: 13),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _primaryText(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _secondaryText(context),
                    fontSize: 10.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context,
            eyebrow: 'YOUR AYUBO ACCOUNT',
            title: isDe ? 'Ihre Mitgliedschaft' : 'Your membership hub',
            description: isDe
                ? 'Verwalten Sie Ihr Guthaben und entdecken Sie Ihre Vorteile.'
                : 'Manage your wallet and explore your membership benefits.',
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = (constraints.maxWidth - 12) / 2;

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: actionCard(
                      icon: Icons.account_balance_wallet_outlined,
                      title: isDe ? 'Mein Wallet' : 'My Wallet',
                      subtitle: isDe
                          ? 'Guthaben und Gutscheine ansehen'
                          : 'View your credit and vouchers',
                      onTap: _openMyVouchers,
                      featured: true,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: actionCard(
                      icon: Icons.stars_rounded,
                      title: isDe ? 'Treuepunkte' : 'Loyalty Points',
                      subtitle: isDe
                          ? 'Punkte und Prämien entdecken'
                          : 'Explore your points and rewards',
                      onTap: _openLoyalty,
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
  // 3. MEMBERSHIP PLANS
  // ---------------------------------------------------------------------------

  String _planAsset(int rank) => switch (rank % 3) {
    0 => 'assets/images/cinnamon plantation.jpg',
    1 => 'assets/images/pepper plantation.jpg',
    _ => 'assets/images/tea plantation.jpg',
  };

  Widget _buildPlansSection(BuildContext context) {
    final isDe = _isGerman;

    return Padding(
      key: _plansKey,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionHeading(
            context,
            eyebrow: 'CHOOSE YOUR EXPERIENCE',
            title: isDe ? 'Mitgliedschaftspläne' : 'Membership plans',
            description: isDe
                ? 'Wählen Sie den passenden Plan für Ihren Alltag.'
                : 'Find the membership that fits your lifestyle.',
          ),
          if (_plans.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _surface(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border(context)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.spa_outlined, color: _gold, size: 28),
                  const SizedBox(height: 9),
                  Text(
                    isDe
                        ? 'Derzeit sind keine Pläne verfügbar.'
                        : 'No membership plans available currently.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _secondaryText(context),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < _plans.length; i++)
              _buildPlanCard(context, _plans[i], i, tierColor(i)),
        ],
      ),
    );
  }

  Widget _buildPlanCard(
    BuildContext context,
    PlanData plan,
    int rank,
    Color accent,
  ) {
    final isDark = AppTheme.isDark(context);
    final l10n = AppLocalizations.of(context);
    final isDe = _isGerman;

    final rawBenefits = plan['benefits'];
    final benefits = rawBenefits is List ? rawBenefits : const [];

    final priceCents = _asInt(plan['price_cents']);
    final creditCents = _asInt(plan['credit_cents']);

    final discountPercent =
        _asDouble(plan['discount_percent']) ??
        _asDouble(plan['discount_percentage']);

    final durationMonths = _asInt(plan['duration_months']);
    final planId = _asInt(plan['id']);

    final planName = plan['name']?.toString().trim();
    final planDescription = plan['description']?.toString().trim();

    final membership = _membership;
    final membershipPlan = _toStringMap(membership?['plan']);

    final membershipPlanId =
        _asInt(membership?['plan_id']) ?? _asInt(membershipPlan?['id']);

    final isCurrent =
        _isActiveMember &&
        membershipPlanId != null &&
        membershipPlanId == planId;

    final purchaseBlocked = membershipBlocksJoining(membership);
    final variantId = _asInt(plan['variant_id']);

    final canPurchasePlan =
        priceCents != null && (planId != null || variantId != null);

    final durationText = durationMonths != null && durationMonths > 0
        ? (isDe ? '$durationMonths Monate' : '$durationMonths Months')
        : (isDe ? 'Jahresplan' : 'Annual Plan');

    final cardBackground = isDark ? const Color(0xFF19231D) : _paper;

    return Container(
      margin: const EdgeInsets.only(bottom: 17),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cardBackground,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: isCurrent ? _gold : _border(context),
          width: isCurrent ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.055),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image-led plan header.
          SizedBox(
            height: 126,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  _planAsset(rank),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: _forest,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.spa_rounded,
                      color: _gold,
                      size: 32,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.78),
                        Colors.black.withValues(alpha: 0.18),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  top: 13,
                  right: 13,
                  bottom: 13,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _gold.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                durationText.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF27392D),
                                  fontSize: 8,
                                  letterSpacing: 0.7,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isCurrent)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _gold,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                l10n?.currentPlan ?? 'ACTIVE',
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Color(0xFF263D30),
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Text(
                        planName?.isNotEmpty == true ? planName! : 'Plan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 5),
                      _goldLine(width: 30),
                    ],
                  ),
                ),
                if (priceCents != null && !isCurrent)
                  Positioned(
                    right: 12,
                    bottom: 11,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F1E4),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _gold.withValues(alpha: 0.7)),
                      ),
                      child: Text(
                        formatCents(priceCents),
                        style: const TextStyle(
                          color: Color(0xFF263D30),
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Plan details and benefits.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    if (creditCents != null && creditCents > 0)
                      _valueBadge(
                        context,
                        icon: Icons.account_balance_wallet_outlined,
                        label:
                            '${isDe ? 'Guthaben' : 'Shopping credit'} · ${formatCents(creditCents)}',
                      ),
                    if (discountPercent != null && discountPercent > 0)
                      _valueBadge(
                        context,
                        icon: Icons.sell_outlined,
                        label:
                            '${discountPercent.toStringAsFixed(0)}% ${isDe ? 'Rabatt' : 'discount'}',
                      ),
                  ],
                ),

                if (planDescription != null && planDescription.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    planDescription,
                    style: TextStyle(
                      color: _secondaryText(context),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],

                if (benefits.isNotEmpty) ...[
                  const SizedBox(height: 13),
                  Text(
                    isDe ? 'IHRE VORTEILE' : 'MEMBERSHIP BENEFITS',
                    style: const TextStyle(
                      color: _deepGold,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 9),
                  for (final benefit in benefits.take(_previewCount))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: BenefitLine(
                        benefit: benefit is Map<String, dynamic>
                            ? benefit
                            : {
                                'kind': 'perk',
                                'description': benefit.toString(),
                              },
                        color: accent,
                      ),
                    ),
                ],

                const SizedBox(height: 15),

                // Buttons remain in a bounded row and support longer labels.
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _openPlan(plan, accent),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _primaryText(context),
                          side: BorderSide(
                            color: _gold.withValues(alpha: 0.75),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          l10n?.viewDetails ?? 'View details',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed:
                            isCurrent || purchaseBlocked || !canPurchasePlan
                            ? null
                            : () => _quickJoin(plan),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _forest,
                          disabledBackgroundColor: isDark
                              ? Colors.white12
                              : const Color(0xFFE4E1D9),
                          foregroundColor: const Color(0xFFE8CC97),
                          disabledForegroundColor: isDark
                              ? Colors.white38
                              : Colors.black38,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          isCurrent
                              ? (l10n?.currentPlan ?? 'Active')
                              : purchaseBlocked
                              ? (isDe ? 'Nicht verfügbar' : 'Unavailable')
                              : (l10n?.joinNow ?? 'Join plan'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _valueBadge(
    BuildContext context, {
    required IconData icon,
    required String label,
  }) {
    final isDark = AppTheme.isDark(context);

    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? _gold.withValues(alpha: 0.13) : const Color(0xFFF2EBDD),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: isDark ? const Color(0xFFE3C38F) : _deepGold,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? const Color(0xFFE3C38F) : _deepGold,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MAIN BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDe = _isGerman;

    Widget body;

    if (_loading && _data == null) {
      body = const Center(
        child: CircularProgressIndicator(color: _gold, strokeWidth: 2.5),
      );
    } else if (_error != null && _data == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.spa_rounded, size: 48, color: _gold),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: _primaryText(context)),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(l10n?.retry ?? 'Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _forest,
                  foregroundColor: const Color(0xFFE8CC97),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        color: _deepGold,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            _buildHeroSection(context),
            _buildQuickActionStrip(context),
            _buildPlansSection(context),
            const SizedBox(height: 12),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: _pageBackground(context),
      appBar: AppHeader(
        title: l10n?.familyTitle ?? 'Ayubo Family',
        subtitle:
            l10n?.familySubtitle ??
            (isDe
                ? 'Exklusive Bio-Wellness-Mitgliedschaft'
                : 'Exclusive organic wellness membership'),
        user: _user,
        showBackButton: Navigator.canPop(context),
        onProfileClosed: _load,
      ),
      body: body,
      bottomNavigationBar: AppBottomBar(currentIndex: 2, user: _user),
    );
  }
}
