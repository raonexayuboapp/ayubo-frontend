import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/admin_menu_screen.dart';
import '../../screens/profile_screen.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_prompt_dialog.dart';
import '../notification_button.dart';

class HomeHeader extends StatelessWidget {
  final Map<String, dynamic>? user;
  final VoidCallback onProfileClosed;
  final VoidCallback onOpenSettings;

  const HomeHeader({
    super.key,
    required this.user,
    required this.onProfileClosed,
    required this.onOpenSettings,
  });

  bool get _isGuest => user == null || user!.isEmpty || user!['id'] == null;

  String? _greetingText(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hour = DateTime.now().hour;

    final greeting = hour < 12
        ? (l10n?.greetingMorning ?? 'Good morning')
        : (hour < 17
              ? (l10n?.greetingAfternoon ?? 'Good afternoon')
              : (l10n?.greetingEvening ?? 'Good evening'));

    final firstName = user?['first_name'] as String?;

    if (firstName != null && firstName.trim().isNotEmpty) {
      return '$greeting, ${firstName.trim()}';
    }

    return null;
  }

  Future<void> _handleProfileTap(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final isDe = l10n?.localeName.startsWith('de') ?? false;

    if (_isGuest && !await ApiService.instance.hasToken()) {
      if (!context.mounted) return;

      final loggedUser = await showAuthPrompt(
        context,
        title: isDe ? 'Ayubo-Konto' : 'Ayubo Account',
        message: isDe
            ? 'Melden Sie sich an oder erstellen Sie ein Konto, um Ihr Profil anzuzeigen, Adressen zu verwalten und Ihren Bestellverlauf einzusehen.'
            : 'Sign in or create an account to view your profile, manage addresses, and check order history.',
      );

      if (loggedUser == null || !context.mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProfileScreen(user: loggedUser)),
      );

      onProfileClosed();
      return;
    }

    if (!context.mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProfileScreen(user: user ?? const {})),
    );

    onProfileClosed();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAdmin = user?['role'] == 'admin';
    final greeting = _greetingText(context);

    const actionSize = 48.0;
    final wingWidth = isAdmin || !_isGuest ? actionSize * 2 : actionSize;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppTheme.emeraldDark,
        image: DecorationImage(
          image: AssetImage('assets/images/tea plantation.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.center,
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.emeraldDark.withValues(alpha: 0.48),
              const Color(0xFF10251A).withValues(alpha: 0.64),
              AppTheme.emeraldDark,
            ],
            stops: const [0, 0.65, 1],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: wingWidth,
                      child: Row(
                        children: [
                          if (!_isGuest)
                            NotificationButton(
                              user: user,
                              color: AppTheme.brandGold,
                            ),
                          _headerAction(
                            tooltip: l10n?.settingsTitle ?? 'Settings',
                            icon: Icons.tune_rounded,
                            onPressed: onOpenSettings,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset(
                            'assets/images/Ayubo_logo.png',
                            width: 65,
                            height: 65,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.spa_rounded,
                              size: 24,
                              color: AppTheme.brandGold,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: wingWidth,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (isAdmin)
                            _headerAction(
                              tooltip: 'Admin Panel',
                              icon: Icons.admin_panel_settings_outlined,
                              accent: true,
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AdminMenuScreen(
                                      currentUserId: user?['id'] as int? ?? 0,
                                    ),
                                  ),
                                );
                              },
                            ),
                          _headerAction(
                            tooltip: l10n?.navProfile ?? 'Profile',
                            icon: _isGuest
                                ? Icons.person_outline_rounded
                                : Icons.person_rounded,
                            onPressed: () => _handleProfileTap(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (greeting != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    greeting,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    bool accent = false,
  }) {
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        padding: EdgeInsets.zero,
        foregroundColor: accent ? AppTheme.brandGold : Colors.white,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 23),
    );
  }
}
