import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../shared/constants/app_constants.dart';
import '../theme/app_theme.dart';
import '../utils/local_prefs.dart';
import '../utils/responsive_helper.dart';
import '../../core/routing/app_routes.dart';
import 'app_sidebar.dart';
import 'dashboard_frame.dart';
import 'app_top_navbar.dart';
import 'doctor_search_scope.dart';
import 'push_permission_prompt.dart';

/// The shared authenticated shell that wraps every protected page.
///
/// Renders the sidebar on the left and top navbar + content on the right.
/// The sidebar spans full height (logo is inside the sidebar per Figma).
///
/// On a desktop window the doctor's shell is laid out on the 1440 × 1024
/// Figma frame and scaled to the window ([fitToWindow]), so every screen shows
/// the design's proportions with nothing pushed below the fold.
class ShellLayout extends StatefulWidget {
  const ShellLayout({
    super.key,
    required this.role,
    required this.child,
  });
  final String role;
  final Widget child;

  /// Where this browser keeps whether the pharmacy's sidebar is collapsed.
  static const sidebarCollapsedKey = 'pholders.sidebar.collapsed';

  /// Where it keeps each role's choice: the pharmacy's as before, the
  /// doctor's apart, so one does not decide for the other.
  static String sidebarCollapsedKeyFor(String role) =>
      role == AppConstants.rolePharmacy
          ? sidebarCollapsedKey
          : '$sidebarCollapsedKey.$role';

  /// The Figma frame the doctor pages are drawn on.
  static const Size designFrame = Size(1440, 1024);

  /// How much a window of [window] size scales the design frame: whichever of
  /// width and height is tighter, never enlarged, and not shrunk past the
  /// point where text stops being readable.
  static double fitScale(Size window) => math
      .min(
        1.0,
        math.min(
          window.width / designFrame.width,
          window.height / designFrame.height,
        ),
      )
      .clamp(0.6, 1.0)
      .toDouble();

  /// Lays [child] out as if the window were [window] / [scale], then draws it
  /// [scale] times smaller, so it fills the window exactly. The layout space
  /// is always at least the design frame on the tighter side and wider or
  /// taller on the other, which the flexible layout takes up.
  static Widget fitToWindow({
    required BuildContext context,
    required double scale,
    required Widget child,
  }) {
    final media = MediaQuery.of(context);
    final logical = media.size / scale;
    return MediaQuery(
      data: media.copyWith(size: logical),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: logical, child: child),
      ),
    );
  }

  @override
  State<ShellLayout> createState() => _ShellLayoutState();
}

class _ShellLayoutState extends State<ShellLayout> {
  /// The top bar's search, read by the dashboard's patients table.
  final _query = ValueNotifier<String>('');
  String? _location;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// This user's choice from the sidebar's collapse button, kept in this
  /// browser so it holds after a reload. Null until they press it: then the
  /// sidebar is expanded on a desktop and collapsed on a tablet. Settings
  /// pages no longer fold it away by themselves.
  late bool? _collapsedChoice =
      switch (readLocalPref(ShellLayout.sidebarCollapsedKeyFor(widget.role))) {
    '1' => true,
    '0' => false,
    _ => null,
  };

  void _setCollapsed(bool value) {
    setState(() => _collapsedChoice = value);
    writeLocalPref(
        ShellLayout.sidebarCollapsedKeyFor(widget.role), value ? '1' : '0');
  }

  /// [canCollapse] is false in the phone's drawer, which is always open in
  /// full and has no button.
  Widget _buildSidebar({required bool collapsed, bool canCollapse = true}) {
    final folded = canCollapse ? _collapsedChoice ?? collapsed : false;
    final toggle = canCollapse ? () => _setCollapsed(!folded) : null;
    // One sidebar for both roles since 2026-12-15, so the pharmacy portal
    // looks like the doctor's.
    return AppSidebar(
      role: widget.role,
      collapsed: folded,
      onToggleCollapsed: toggle,
    );
  }

  @override
  Widget build(BuildContext context) {
    // A search belongs to the page it was typed on: start afresh on another.
    // Cleared after this frame: changing it now would rebuild its readers
    // in the middle of building.
    final location = GoRouterState.of(context).matchedLocation;
    if (_location != null && _location != location) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _query.value = '';
      });
    }
    _location = location;

    final isDoctor = widget.role == AppConstants.roleDoctor;
    final window = MediaQuery.sizeOf(context);
    final scale = ShellLayout.fitScale(window);
    final fit = isDoctor &&
        window.width >= AppTheme.desktopBreakpoint &&
        scale < 1;

    final shell = Builder(builder: _buildShell);
    final scoped = PushPermissionPrompt(
      child: DoctorSearchScope(query: _query, child: shell),
    );
    return fit
        ? ShellLayout.fitToWindow(context: context, scale: scale, child: scoped)
        : scoped;
  }

  /// The pharmacy's list pages, which sit on the doctor's rounded panel. The
  /// dashboard draws its own; settings and the detail pages keep their forms.
  static const Set<String> _panelledPharmacyPages = {
    AppRoutes.pharmacyOrders,
    AppRoutes.pharmacyPrescriptions,
    AppRoutes.pharmacyInventory,
    AppRoutes.pharmacyDispensingQueue,
    AppRoutes.pharmacyPatients,
    AppRoutes.pharmacyReports,
    AppRoutes.pharmacyBilling,
  };

  Widget _framed(BuildContext context, {required bool compact}) {
    if (widget.role != AppConstants.rolePharmacy ||
        !_panelledPharmacyPages.contains(_location)) {
      return widget.child;
    }
    return Padding(
      padding: DashboardFrame.outerPadding(compact: compact),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: widget.child,
      ),
    );
  }

  Widget _buildShell(BuildContext context) {
    final isDesktop = ResponsiveHelper.isDesktop(context);
    final isTablet = ResponsiveHelper.isTablet(context);
    final isMobile = ResponsiveHelper.isMobile(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      drawer: isMobile
          ? Drawer(
              child: _buildSidebar(collapsed: false, canCollapse: false),
            )
          : null,
      body: Row(
        children: [
          // Sidebar spans full height
          if (isDesktop)
            _buildSidebar(collapsed: false),
          if (isTablet)
            _buildSidebar(collapsed: true),

          // Right side: top navbar + page content
          Expanded(
            child: Container(
              color: Colors.white,
              child: Column(
                children: [
                  Builder(
                    builder: (context) => AppTopNavbar(
                      role: widget.role,
                      onMenuTap: isMobile
                          ? () => Scaffold.of(context).openDrawer()
                          : null,
                    ),
                  ),
                  Expanded(
                    child: _framed(context, compact: isMobile),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
