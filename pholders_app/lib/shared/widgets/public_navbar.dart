import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/routing/app_routes.dart';
import '../constants/contact_emails.dart';
import '../constants/landing_keys.dart';
import '../theme/app_theme.dart';

/// The public-facing top navigation bar used on all unauthenticated screens:
/// Landing, Login, Register, Verify Account, Forgot Password.
///
/// Single source of truth — no auth page defines its own navbar.
///
/// [actionLabel]  — text on the right-hand button ('Login' or 'Signup').
/// [actionRoute]  — GoRouter route the button navigates to.
/// [onNavLinkTap] — optional scroll callback. Pass from [LandingPage] only.
///                  On other pages leave null — tapping navigates to /get-started.
class PublicNavbar extends StatelessWidget {
  const PublicNavbar({
    super.key,
    required this.actionLabel,
    required this.actionRoute,
    this.onNavLinkTap,
  });
  final String actionLabel;
  final String actionRoute;

  /// Scroll callback provided by [LandingPage].
  /// Receives the [GlobalKey] of the section to scroll to.
  final void Function(GlobalKey key)? onNavLinkTap;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    // Phones and tablets get the logo and the menu; the button goes in the
    // menu with everything else.
    final isDesktop = !AppTheme.isTouchLayout(size);
    // The Figma frame is 1440 wide; narrower desktops shrink the type, the
    // logo and the gaps, or the links ran 80px past the bar at 1024.
    final roomy = width >= 1280;
    final linkSize = roomy ? 22.0 : 16.0;

    return Container(
      height: isDesktop ? 88 : 64,
      decoration: BoxDecoration(
        color: AppTheme.landingAqua.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(25),
      ),
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 24 : 12),
      child: Row(
        children: [
          // ── Nav links + icon (desktop only) ─────────────────────────────────
          if (isDesktop)
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _NavLinkButton(
                    label: 'Features',
                    fontSize: linkSize,
                    onTap: () => _handleTap(context, LandingKeys.features),
                  ),
                  _NavLinkButton(
                    label: 'About',
                    fontSize: linkSize,
                    onTap: () => _handleTap(context, LandingKeys.about),
                  ),
                  _NavLinkButton(
                    label: 'Services',
                    fontSize: linkSize,
                    onTap: () => _handleTap(context, LandingKeys.services),
                  ),
                  // PHolders icon between Services and How It Works
                  Image.asset(
                    'assets/PHolders-icon.png',
                    height: roomy ? 64 : 48,
                    fit: BoxFit.contain,
                  ),
                  _NavLinkButton(
                    label: 'How It Works',
                    fontSize: linkSize,
                    onTap: () => _handleTap(context, LandingKeys.howItWorks),
                  ),
                  _NavLinkButton(
                    label: 'Contact',
                    fontSize: linkSize,
                    onTap: () => _handleTap(context, LandingKeys.support),
                  ),
                ],
              ),
            )
          else ...[
            // Phones and tablets had only the action button here, so the
            // Features, About, Services, How It Works and Contact pages could
            // not be reached. The logo, and the links in a menu.
            Image.asset(
              'assets/PHolders-icon.png',
              height: 40,
              fit: BoxFit.contain,
            ),
            const Spacer(),
            IconButton(
              key: const ValueKey('public-menu'),
              tooltip: 'Menu',
              icon: const Icon(Icons.menu, color: AppTheme.landingTeal),
              onPressed: () => _openMenu(context),
            ),
          ],

          if (isDesktop) ...[
            SizedBox(width: roomy ? 52 : 24),

            // ── Action button (Login / Signup) ─────────────────────────────────
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => context.go(actionRoute),
                child: Container(
                  height: 48,
                  padding: EdgeInsets.symmetric(
                      horizontal: roomy ? 34 : 24),
                  decoration: BoxDecoration(
                    color: AppTheme.landingAqua,
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(color: AppTheme.landingTeal),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    actionLabel,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: linkSize,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Slides the side menu in from the right, over the page dimmed and
  /// blurred. Tapping the page beside it, its close button or Escape slides
  /// it away.
  void _openMenu(BuildContext context) {
    String? here;
    try {
      here = GoRouterState.of(context).uri.path;
    } catch (_) {
      // Not under a route: no link is marked as the current page.
    }
    showGeneralDialog<void>(
      context: context,
      barrierLabel: 'Close menu',
      // The menu draws its own backdrop, which fades and blurs.
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (menuContext, animation, _) {
        void close() => Navigator.of(menuContext).pop();
        return _PublicSideMenu(
          animation: animation,
          here: here,
          onClose: close,
          onGo: (route) {
            close();
            context.go(route);
          },
          onEmail: () async {
            try {
              await launchUrl(
                  Uri(scheme: 'mailto', path: ContactEmails.support));
            } catch (_) {
              // No email app: the address is on the card to copy.
            }
          },
        );
      },
    );
  }

  void _handleTap(BuildContext context, GlobalKey key) {
    if (onNavLinkTap != null) {
      // On landing page — navigate to the corresponding page
      if (key == LandingKeys.features) {
        context.go(AppRoutes.features);
      } else if (key == LandingKeys.about) {
        context.go(AppRoutes.about);
      } else if (key == LandingKeys.services) {
        context.go(AppRoutes.services);
      } else if (key == LandingKeys.howItWorks) {
        context.go(AppRoutes.howItWorks);
      } else if (key == LandingKeys.support) {
        context.go(AppRoutes.contact);
      }
    } else {
      // On another page — navigate to the corresponding page
      if (key == LandingKeys.features) {
        context.go(AppRoutes.features);
      } else if (key == LandingKeys.about) {
        context.go(AppRoutes.about);
      } else if (key == LandingKeys.services) {
        context.go(AppRoutes.services);
      } else if (key == LandingKeys.howItWorks) {
        context.go(AppRoutes.howItWorks);
      } else if (key == LandingKeys.support) {
        context.go(AppRoutes.contact);
      } else {
        context.go(AppRoutes.landing);
      }
    }
  }
}

/// A tappable nav link with hover underline effect.
class _NavLinkButton extends StatefulWidget {
  const _NavLinkButton({
    required this.label,
    required this.fontSize,
    required this.onTap,
  });
  final String label;
  final double fontSize;
  final VoidCallback onTap;

  @override
  State<_NavLinkButton> createState() => _NavLinkButtonState();
}

class _NavLinkButtonState extends State<_NavLinkButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 150),
          style: TextStyle(
            fontSize: widget.fontSize,
            fontWeight: FontWeight.w400,
            color: _hovered ? AppTheme.landingTeal : Colors.black,
            decoration:
                _hovered ? TextDecoration.underline : TextDecoration.none,
            decorationColor: AppTheme.landingTeal,
          ),
          child: Text(widget.label),
        ),
      ),
    );
  }
}

/// The public site's side menu: a white panel with the logo and tagline on
/// a soft teal header, the pages as rows with an icon tile each (the current
/// one filled teal), a card with the support address, and the buttons to
/// sign in or create an account. The rows slide in one after another.
class _PublicSideMenu extends StatelessWidget {
  const _PublicSideMenu({
    required this.animation,
    required this.here,
    required this.onClose,
    required this.onGo,
    required this.onEmail,
  });

  /// The route's animation: 0 closed, 1 open.
  final Animation<double> animation;

  /// The current page's path, to mark its row.
  final String? here;
  final VoidCallback onClose;
  final ValueChanged<String> onGo;
  final VoidCallback onEmail;

  static const _pages = [
    ('Home', Icons.home_outlined, AppRoutes.landing),
    ('Features', Icons.auto_awesome_outlined, AppRoutes.features),
    ('About', Icons.info_outline, AppRoutes.about),
    ('Services', Icons.medical_services_outlined, AppRoutes.services),
    ('How It Works', Icons.route_outlined, AppRoutes.howItWorks),
    ('Contact', Icons.mail_outline, AppRoutes.contact),
  ];

  static const Color _ink = Color(0xFF1F2937);
  static const Color _muted = Color(0xFF6B7280);
  static const Color _tile = Color(0xFFE8F7F7);
  static const Color _activeRow = Color(0xFFF0FAFA);
  static const Color _card = Color(0xFFF3F5F5);

  @override
  Widget build(BuildContext context) {
    final open = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final width = math.min(320.0, MediaQuery.sizeOf(context).width * 0.86);

    return Stack(
      children: [
        // The page behind, dimmed and blurred; a tap on it closes the menu.
        Positioned.fill(
          child: FadeTransition(
            opacity: open,
            child: GestureDetector(
              key: const ValueKey('public-menu-backdrop'),
              onTap: onClose,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: const ColoredBox(color: Color(0x4D0F2F31)),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: SlideTransition(
            position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                .animate(open),
            child: Material(
              key: const ValueKey('public-side-menu'),
              color: Colors.white,
              elevation: 16,
              shadowColor: const Color(0x66309CA3),
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(28)),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: width,
                height: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(context),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        children: [
                          const Padding(
                            padding: EdgeInsets.fromLTRB(8, 4, 8, 10),
                            child: Text(
                              'EXPLORE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                                color: _muted,
                              ),
                            ),
                          ),
                          for (final (i, (label, icon, route))
                              in _pages.indexed)
                            _staggered(i, _row(label, icon, route)),
                          const SizedBox(height: 16),
                          _staggered(_pages.length, _helpCard()),
                        ],
                      ),
                    ),
                    _actions(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          20, MediaQuery.paddingOf(context).top + 20, 12, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE3F6F6), Colors.white],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(7),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x22309CA3),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Image.asset('assets/PHolders-icon.png'),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PHOLDERS',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    color: AppTheme.landingTeal,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Healthcare that works for you',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: _muted),
                ),
              ],
            ),
          ),
          Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: 'Close menu',
              icon: const Icon(Icons.close_rounded, color: _ink, size: 20),
              onPressed: onClose,
            ),
          ),
        ],
      ),
    );
  }

  /// [child] slides and fades in a moment after the one above it.
  Widget _staggered(int index, Widget child) {
    final start = math.min(0.25 + index * 0.08, 0.7);
    final step = CurvedAnimation(
      parent: animation,
      curve: Interval(start, math.min(start + 0.4, 1), curve: Curves.easeOut),
    );
    return FadeTransition(
      opacity: step,
      child: SlideTransition(
        position:
            Tween(begin: const Offset(0.12, 0), end: Offset.zero).animate(step),
        child: child,
      ),
    );
  }

  Widget _row(String label, IconData icon, String route) {
    final active = here == route;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? _activeRow : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => onGo(route),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: active ? AppTheme.landingTeal : _tile,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon,
                      size: 20,
                      color: active ? Colors.white : AppTheme.landingTeal),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? AppTheme.landingTeal : _ink,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color:
                      active ? AppTheme.landingTeal : const Color(0xFFB8C2C2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _helpCard() {
    return Material(
      color: _card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const ValueKey('public-menu-email'),
        onTap: onEmail,
        borderRadius: BorderRadius.circular(18),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.support_agent_rounded,
                  color: AppTheme.landingTeal, size: 26),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Need a hand?',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      ContactEmails.support,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 13, color: AppTheme.landingTeal),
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

  Widget _actions(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 14, 16, MediaQuery.paddingOf(context).bottom + 16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFEDF0F0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.landingTeal, AppTheme.landingAqua],
              ),
              borderRadius: BorderRadius.circular(25),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40309CA3),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: const ValueKey('public-menu-signup'),
                onTap: () => onGo(AppRoutes.register),
                borderRadius: BorderRadius.circular(25),
                child: const SizedBox(
                  height: 50,
                  child: Center(
                    child: Text(
                      'Create account',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            key: const ValueKey('public-menu-login'),
            onPressed: () => onGo(AppRoutes.login),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              foregroundColor: AppTheme.landingTeal,
              side: const BorderSide(color: AppTheme.landingTeal, width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
              textStyle:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            child: const Text('Log in'),
          ),
          const SizedBox(height: 12),
          Text(
            '\u00A9 ${DateTime.now().year} PHolders',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: _muted),
          ),
        ],
      ),
    );
  }
}
