import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/family_screen.dart';
import '../../theme/app_theme.dart';
import '../../utils/money.dart';

class HomeMembershipCard extends StatelessWidget {
  final Map<String, dynamic>? user;
  final Map<String, dynamic>? membership;

  const HomeMembershipCard({super.key, required this.user, this.membership});

  bool get _isMember =>
      user != null &&
      user!.isNotEmpty &&
      user!['id'] != null &&
      membership != null &&
      membership!['status'] == 'active';

  String _localizedPlanName({
    required Map<String, dynamic>? membership,
    required Map<String, dynamic>? plan,
    required bool isDe,
    required String fallback,
  }) {
    final languageKeys = isDe
        ? ['name_de', 'name_de_DE', 'nameDe', 'name_en', 'name']
        : ['name_en', 'name_en_US', 'nameEn', 'name_de', 'name'];

    for (final key in languageKeys) {
      final value = plan?[key] ?? membership?[key];

      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    return fallback;
  }

  String _localizedStatus(String? status, bool isDe) {
    switch (status) {
      case 'active':
        return isDe ? 'AKTIV' : 'ACTIVE';
      case 'expired':
        return isDe ? 'ABGELAUFEN' : 'EXPIRED';
      case 'inactive':
        return isDe ? 'INAKTIV' : 'INACTIVE';
      case 'cancelled':
        return isDe ? 'GEKÜNDIGT' : 'CANCELLED';
      default:
        return isDe ? 'MITGLIEDSCHAFT' : 'MEMBERSHIP';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final l10n = AppLocalizations.of(context);
    final isDe = l10n?.localeName.startsWith('de') ?? false;

    final status = membership?['status'] as String?;

    final isExpired =
        status == 'expired' || status == 'inactive' || status == 'cancelled';

    final plan = membership?['plan'] as Map<String, dynamic>?;

    final planName = _localizedPlanName(
      membership: membership,
      plan: plan,
      isDe: isDe,
      fallback: isDe ? 'Ayubo Mitglied' : 'Ayubo Member',
    );

    final creditCents = (membership?['credit_cents'] as num?)?.toInt();

    final statusLabel = _localizedStatus(status, isDe);

    final title = _isMember
        ? (isDe ? 'Ayubo Mitglied' : 'Ayubo Member')
        : (isExpired ? planName : (l10n?.familyTitle ?? 'Ayubo Family'));

    final description = _isMember
        ? (creditCents != null && creditCents > 0
              ? '${l10n?.availableCredit ?? (isDe ? 'Verfügbares Guthaben' : 'Available Credit')}: ${formatCents(creditCents)}'
              : (l10n?.memberPrivileges ??
                    (isDe
                        ? 'Exklusive Mitgliedervorteile'
                        : 'Exclusive member privileges')))
        : (isExpired
              ? (isDe
                    ? 'Erneuern Sie Ihre Mitgliedschaft für alle Vorteile'
                    : 'Renew your membership to restore benefits')
              : (l10n?.membershipPromoDesc ??
                    (isDe
                        ? '100 % Guthaben zurück und exklusive Mitgliederrabatte'
                        : '100% credit back & exclusive member savings')));

    final actionLabel = _isMember
        ? (l10n?.viewDetails ?? (isDe ? 'Details' : 'View'))
        : (isExpired
              ? (isDe ? 'Erneuern' : 'Renew')
              : (l10n?.exploreMembership ?? (isDe ? 'Entdecken' : 'Explore')));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  FamilyScreen(user: user ?? const {}, initialSection: 0),
            ),
          );
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF132219) : const Color(0xFFF4F7F4),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppTheme.brandGold.withValues(alpha: isDark ? 0.45 : 0.4),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.brandGold.withValues(
                  alpha: isDark ? 0.08 : 0.05,
                ),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.brandGold.withValues(alpha: 0.18),
                  border: Border.all(
                    color: AppTheme.brandGold.withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
                child: Icon(
                  _isMember
                      ? Icons.workspace_premium_rounded
                      : Icons.card_membership_rounded,
                  color: AppTheme.brandGoldDark,
                  size: 24,
                ),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.2,
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                        ),

                        if (_isMember) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.brandGold,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'VIP',
                              style: TextStyle(
                                color: Color(0xFF1B4332),
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ] else if (isExpired) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade700.withValues(
                                alpha: 0.18,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.amber.shade700.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                color: Colors.amber.shade800,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 3),

                    Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.brandGold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel,
                      style: const TextStyle(
                        color: AppTheme.brandGoldDark,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: AppTheme.brandGoldDark,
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
}
