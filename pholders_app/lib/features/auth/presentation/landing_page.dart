import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../shared/constants/landing_keys.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/hide_on_scroll_header.dart';
import '../../../shared/widgets/public_hero_header.dart';
import '../../../shared/widgets/public_navbar.dart';
import 'widgets/login_panel.dart';
import 'widgets/signup_kit.dart';
import 'widgets/signup_panel.dart';

/// What the teal circle holds.
enum LandingPanel {
  /// /get-started: the doctors and the Get Started slider.
  landing,

  /// /login: the sign-in form.
  login,

  /// /register: step 1 of creating an account.
  signup;

  /// Login and signup are forms: the circle moves up to hold them and the
  /// page is held to the window, without scrolling.
  bool get isForm => this != landing;
}

/// Landing, Login and Signup — Figma "Main screen - 2", "Doctor login" and
/// "Doctor Create account 1".
///
/// The designs share the headline and the teal circle; only what sits in the
/// circle differs ([LandingPanel]). All three routes build this page under one
/// page key, so moving between them updates it in place and the circle's
/// contents animate across instead of the whole page being replaced.
class LandingPage extends StatefulWidget {
  const LandingPage({super.key, this.panel = LandingPanel.landing});

  final LandingPanel panel;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();

  /// 0 = Landing, 1 = a form. Moves only when the route switches, so the
  /// circle glides between the two layouts but follows window resizes at once.
  late final AnimationController _swap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
    value: widget.panel.isForm ? 1 : 0,
  );

  @override
  void didUpdateWidget(LandingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.panel.isForm != oldWidget.panel.isForm) {
      _swap.animateTo(widget.panel.isForm ? 1 : 0);
    }
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _swap.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isMobile = size.width < AppTheme.mobileBreakpoint;
    final panel = widget.panel;

    // Login offers Signup; Landing and Signup offer Login.
    final toSignup = panel == LandingPanel.login;

    return Scaffold(
      backgroundColor: Colors.white,
      // The navbar slides away on the way down the page and back on the
      // way up.
      body: HideOnScrollHeader(
        top: 36,
        left: isMobile ? 16 : 80,
        right: isMobile ? 16 : 80,
        header: PublicNavbar(
          actionLabel: toSignup ? 'Signup' : 'Login',
          actionRoute: toSignup ? AppRoutes.register : AppRoutes.login,
          onNavLinkTap: _scrollTo,
        ),
        body: SingleChildScrollView(
          controller: _scrollController,
          // The forms are laid out to fit the window and must not scroll.
          // Phones keep scrolling so the on-screen keyboard cannot hide the
          // fields.
          physics: panel.isForm && !isMobile
              ? const NeverScrollableScrollPhysics()
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 120),
              isMobile
                  ? _MobileContent(panel: panel)
                  : _DesktopHero(
                      screenSize: size,
                      panel: panel,
                      swap: _swap,
                    ),
              SizedBox(key: LandingKeys.features, height: 0),
              SizedBox(key: LandingKeys.about, height: 0),
              SizedBox(key: LandingKeys.services, height: 0),
              SizedBox(key: LandingKeys.howItWorks, height: 0),
              SizedBox(key: LandingKeys.support, height: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// How the circle's contents cross over when the panel changes.
const Duration _swapDuration = Duration(milliseconds: 350);

Widget _swapTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.04),
        end: Offset.zero,
      ).animate(animation),
      child: child,
    ),
  );
}

Widget _swapLayout(Widget? current, List<Widget> previous) {
  return Stack(
    alignment: Alignment.topCenter,
    children: [...previous, if (current != null) current],
  );
}

// ─── Desktop hero ─────────────────────────────────────────────────────────────

/// Laid out on the 1440 × 1024 Figma frames and scaled to fit the viewport, so
/// the teal circle is always cut off by the bottom edge, as in the designs.
///
/// The headline scales with the window. The forms keep their design size and
/// only shrink when the window is too short for them, as the forms never
/// scroll.
class _DesktopHero extends StatelessWidget {
  const _DesktopHero({
    required this.screenSize,
    required this.panel,
    required this.swap,
  });
  final Size screenSize;
  final LandingPanel panel;

  /// 0 = Landing, 1 = a form; places the circle between the two layouts.
  final Animation<double> swap;

  // Figma frame below the 120px navbar spacer.
  static const double _frameWidth = 1440;
  static const double _frameHeight = 904;

  // Space above and below the headline.
  static const double _headerTop = 50;
  static const double _headerGap = 20;

  // Circle and art, measured from the top of the area below the headline.
  static const double _circleDiameter = 924;
  static const double _landingCircleTop = 77;
  static const double _formCircleTop = 25;
  static const double _doctorsWidth = 470;
  static const double _buttonTop = 463;

  /// The forms are not scaled, so their circle never shrinks below this.
  static const double _formMinDiameter = 640;

  // Tablet Landing, as fractions of the circle's diameter: the doctors are
  // 0.6 wide (the picture is 589 tall for 487 wide) and their heads rise
  // 0.08 above the circle, with Get Started a little under their feet.
  static const double _tabletDoctorsWidth = 0.6;
  static const double _doctorsAspect = 589 / 487;
  static const double _tabletHeadsAbove = 0.08;
  static const double _tabletButtonBelowFeet = 0.045;

  /// Around the tablet circle, top and bottom, at the least.
  static const double _tabletMargin = 24;

  @override
  Widget build(BuildContext context) {
    final s = math
        .min(
          screenSize.width / _frameWidth,
          (screenSize.height - 120) / _frameHeight,
        )
        .clamp(0.6, 1.25)
        .toDouble();
    final width = screenSize.width;
    final isTablet = AppTheme.isTouchLayout(screenSize);

    // On a tablet the desktop scale leaves the type small, so Landing sets
    // the headline larger; the forms keep the desktop scale for room.
    final landingHeaderScale = isTablet
        ? math
            .max(
              s,
              math.min(width / 900, (screenSize.height - 120) / 1100),
            )
            .clamp(0.7, 0.95)
            .toDouble()
        : s;

    // The forms are held to the window exactly; Landing may run taller only
    // on a window too short for the smallest scale.
    final heroHeight = panel.isForm
        ? screenSize.height - 120
        : math.max(screenSize.height - 120, _frameHeight * s);

    final formDiameter = math.min(
      math.max(_circleDiameter * s, _formMinDiameter),
      width - 32,
    );

    return AnimatedBuilder(
      animation: swap,
      builder: (context, _) {
        final t = Curves.easeInOutCubic.transform(swap.value);
        final headerScale = lerpDouble(landingHeaderScale, s, t)!;
        return SizedBox(
          height: heroHeight,
          child: Column(
            children: [
              SizedBox(height: _headerTop * headerScale),
              PublicHeroHeader(scale: headerScale),
              SizedBox(height: _headerGap * headerScale),
              // Fills to the bottom of the window, so the circle is cut by
              // it. Measured, as a tablet may wrap the headline.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) =>
                      _circleArea(width, box.maxHeight, t, s, formDiameter),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The circle and what it holds, in [width] x [height] under the headline,
  /// [t] of the way from Landing to a form.
  Widget _circleArea(
    double width,
    double height,
    double t,
    double s,
    double formDiameter,
  ) {
    final isTablet = AppTheme.isTouchLayout(screenSize);

    // Landing's circle: on desktop cut by the bottom of the window, as in
    // the designs; on a tablet whole, in the middle of the room left under
    // the headline, with the doctors in it and Get Started under them.
    final double landingDiameter;
    final double landingCircleTop;
    if (isTablet) {
      landingDiameter = math.max(
        300.0,
        math.min(
          math.min(width * 0.78, 760.0),
          (height - _tabletMargin * 2) / (1 + _tabletHeadsAbove),
        ),
      );
      final top = math.max(
        _tabletMargin,
        (height - landingDiameter * (1 + _tabletHeadsAbove)) / 2,
      );
      landingCircleTop = top + landingDiameter * _tabletHeadsAbove;
    } else {
      landingDiameter = _circleDiameter * s;
      landingCircleTop = _landingCircleTop * s;
    }

    final diameter = lerpDouble(landingDiameter, formDiameter, t)!;
    final circleTop = lerpDouble(landingCircleTop, _formCircleTop * s, t)!;

    final landing = isTablet
        ? _tabletLanding(width, height, landingDiameter, landingCircleTop)
        : SizedBox(
            key: const ValueKey(LandingPanel.landing),
            width: _circleDiameter * s,
            height: height,
            child: Stack(
              children: [
                // Doctors, with Get Started across their legs.
                Positioned(
                  top: 0,
                  left: (_circleDiameter - _doctorsWidth) / 2 * s,
                  width: _doctorsWidth * s,
                  child: Image.asset(
                    'assets/doctors.png',
                    fit: BoxFit.fitWidth,
                  ),
                ),
                Positioned(
                  top: _buttonTop * s,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _GetStartedButton(scale: s),
                  ),
                ),
              ],
            ),
          );

    return SizedBox(
      width: width,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          // The circle glides between its Landing and form positions.
          Positioned(
            top: circleTop,
            left: (width - diameter) / 2,
            width: diameter,
            height: diameter,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.landingTeal,
                shape: BoxShape.circle,
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: _swapDuration,
            transitionBuilder: _swapTransition,
            layoutBuilder: _swapLayout,
            child: switch (panel) {
              LandingPanel.landing => landing,
              LandingPanel.login => _formInCircle(
                  LandingPanel.login,
                  const LoginPanel(fieldWidth: 350),
                  diameter: formDiameter,
                  height: height,
                  scale: s,
                ),
              LandingPanel.signup => _formInCircle(
                  LandingPanel.signup,
                  const SignupPanel(),
                  diameter: formDiameter,
                  height: height,
                  scale: s,
                ),
            },
          ),
        ],
      ),
    );
  }

  /// Landing on a tablet, [width] x [height]: the doctors standing in the
  /// circle of [diameter] whose top is [circleTop], Get Started under them.
  static Widget _tabletLanding(
    double width,
    double height,
    double diameter,
    double circleTop,
  ) {
    final doctorsWidth = diameter * _tabletDoctorsWidth;
    final doctorsTop = circleTop - diameter * _tabletHeadsAbove;
    final feet = doctorsTop + doctorsWidth * _doctorsAspect;
    // No wider than 0.8 of the circle, where it crosses it.
    final buttonScale = (diameter * 0.8 / _GetStartedButton.width).clamp(0.6, 1.0);
    return SizedBox(
      key: const ValueKey(LandingPanel.landing),
      width: width,
      height: height,
      child: Stack(
        children: [
          Positioned(
            top: doctorsTop,
            left: (width - doctorsWidth) / 2,
            width: doctorsWidth,
            child: Image.asset('assets/doctors.png', fit: BoxFit.fitWidth),
          ),
          Positioned(
            top: feet + diameter * _tabletButtonBelowFeet,
            left: 0,
            right: 0,
            child: Center(child: _GetStartedButton(scale: buttonScale)),
          ),
        ],
      ),
    );
  }

  /// A form laid out in the circle, as wide as it (so the login form's
  /// full-width rule ends at its edges) and shrunk to fit when the window is
  /// too short, since the page does not scroll.
  static Widget _formInCircle(
    LandingPanel panel,
    Widget form, {
    required double diameter,
    required double height,
    required double scale,
  }) {
    return Container(
      key: ValueKey(panel),
      width: diameter,
      height: height,
      padding: EdgeInsets.only(top: _formCircleTop * scale, bottom: 16),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(width: diameter, child: form),
      ),
    );
  }
}

// ─── Mobile ───────────────────────────────────────────────────────────────────

/// On phones: the stacked hero, or a form in a teal card.
class _MobileContent extends StatelessWidget {
  const _MobileContent({required this.panel});
  final LandingPanel panel;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: _swapDuration,
      transitionBuilder: _swapTransition,
      layoutBuilder: _swapLayout,
      child: switch (panel) {
        LandingPanel.landing =>
          const _MobileHero(key: ValueKey(LandingPanel.landing)),
        LandingPanel.login => const _MobileFormDome(
            key: ValueKey(LandingPanel.login),
            fit: true,
            child: LoginPanel(fieldWidth: double.infinity, compact: true),
          ),
        LandingPanel.signup => const _MobileFormDome(
            key: ValueKey(LandingPanel.signup),
            fit: false,
            child: SignupCardScrolls(child: SignupPanel(compact: true)),
          ),
      },
    );
  }
}

/// A form as the desktop shows it, on a phone: the headline at the top, and
/// below it the teal circle, so wide that it rises as a dome, running down to
/// the bottom of the window with the form in it.
class _MobileFormDome extends StatelessWidget {
  const _MobileFormDome({super.key, required this.child, required this.fit});
  final Widget child;

  /// Login: shrunk, if need be, so all of it fits in the window. Signup is
  /// too long to shrink to a size that can still be read: its card keeps
  /// the room the dome has and scrolls inside ([SignupCardScrolls]).
  final bool fit;

  /// The circle's diameter, as a multiple of the window's width: wide
  /// enough that its crown is nearly flat where the fields are.
  static const double _diameterToWidth = 2.3;

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final dome = ClipPath(
      clipper: _DomeClipper(window.width * _diameterToWidth / 2),
      child: ColoredBox(
        color: AppTheme.landingTeal,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
          child: fit
              ? LayoutBuilder(
                  builder: (context, box) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(width: box.maxWidth, child: child),
                  ),
                )
              : child,
        ),
      ),
    );

    final headline = [
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: _MobileHeadline(withSummary: false),
      ),
      const SizedBox(height: 20),
    ];
    return SizedBox(
      // Below the navbar's 120px spacer, down to the bottom of the window.
      height: window.height - 120,
      child: Column(
        // The dome spans the window even when the form in it is shrunk.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...headline, Expanded(child: dome)],
      ),
    );
  }
}

/// A circle of [radius] whose top touches the top edge, and below its
/// middle a rectangle, so the shape runs on down however tall it is.
class _DomeClipper extends CustomClipper<Path> {
  const _DomeClipper(this.radius);
  final double radius;

  @override
  Path getClip(Size size) {
    return Path()
      ..addOval(Rect.fromCircle(
          center: Offset(size.width / 2, radius), radius: radius))
      ..addRect(
          Rect.fromLTRB(0, radius, size.width, math.max(radius, size.height)));
  }

  @override
  bool shouldReclip(_DomeClipper oldClipper) => oldClipper.radius != radius;
}

/// The hero's headline on a phone, and the line under it when [withSummary].
class _MobileHeadline extends StatelessWidget {
  const _MobileHeadline({this.withSummary = true});
  final bool withSummary;

  @override
  Widget build(BuildContext context) {
    // On the landing page the type grows with the phone, so a small one
    // reads as boldly as the desktop; the forms keep it compact for room.
    final width = MediaQuery.sizeOf(context).width;
    final headline = withSummary ? (width * 0.095).clamp(32.0, 40.0) : 30.0;
    final summary = withSummary ? (width * 0.046).clamp(16.0, 18.0) : 15.0;
    return Column(
      children: [
        // Never wider than the phone: a long line shrinks rather than wraps.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: TextStyle(
                fontSize: headline,
                fontWeight: FontWeight.w500,
                color: Colors.black,
                height: 1.2,
              ),
              children: const [
                TextSpan(text: 'A '),
                TextSpan(
                  text: 'Smarter',
                  style: TextStyle(color: AppTheme.landingTeal),
                ),
                TextSpan(text: ' Way to\nManage Patients'),
              ],
            ),
          ),
        ),
        if (withSummary) ...[
          const SizedBox(height: 12),
          Text(
            'Access patient records, create secure digital prescriptions, '
            'and monitor health updates all in one platform.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: summary,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF333333),
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Mobile hero ──────────────────────────────────────────────────────────────

/// The desktop hero on a phone: the headline at the top and the doctors on
/// the teal circle, which rises from the bottom of the window and is cut off
/// by it, with Get Started under their feet.
///
/// Fills the window below the navbar's spacer. The circle, the doctors and
/// the button keep the desktop's proportions, sized to the room left under
/// the headline.
class _MobileHero extends StatelessWidget {
  const _MobileHero({super.key});

  // Desktop proportions, as fractions of the circle's diameter (924 there):
  // the doctors are 470 wide, the circle starts 77 below their heads, and
  // the picture is 589 tall for 487 wide.
  static const double _doctorsWidth = 470 / 924;
  static const double _circleBelowDoctors = 77 / 924;
  static const double _doctorsAspect = 589 / 487;

  /// The least space above and below Get Started, under the doctors' feet.
  static const double _minGapAroundButton = 14;

  /// How much of the circle shows above the window's bottom edge: a little
  /// more than the desktop's half, so the doctors stand well inside it.
  static const double _circleShown = 0.65;

  /// The circle may run past the sides of a phone, as a dome, so on a tall
  /// one the doctors stay close under the headline.
  static const double _maxDiameterToWidth = 1.5;

  /// Between the headline's last line and the doctors' heads.
  static const double _gapAboveDoctors = 8;

  /// Smaller than this and the doctors are too small to make out; the page
  /// scrolls instead.
  static const double _minDiameter = 200;

  /// However small the doctors get, the circle stays wider than the phone,
  /// so it reads as a dome rather than a ball.
  static const double _minCircleToWidth = 1.2;

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    return SizedBox(
      // Below the 120px spacer, down to the bottom of the window.
      height: window.height - 120,
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: _MobileHeadline(),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => _art(box.maxWidth, box.maxHeight),
            ),
          ),
        ],
      ),
    );
  }

  /// The circle, the doctors and the button in [width] x [height]: the
  /// doctors just under the headline, the circle behind them running down
  /// to the bottom edge.
  Widget _art(double width, double height) {
    // Sized so the circle is cut by the bottom edge with the doctors just
    // under the headline, as wide as a phone allows.
    // Get Started sits under the doctors' feet, so they leave it room.
    final buttonScale = (width / 500).clamp(0.62, 0.8);
    final buttonHeight = _GetStartedButton.height * buttonScale;
    final doctorsRoom = height -
        _gapAboveDoctors -
        _minGapAroundButton * 2 -
        buttonHeight;
    const fill = _circleShown + _circleBelowDoctors;
    final diameter = math.max(
      _minDiameter,
      [
        (height - _gapAboveDoctors) / fill,
        width * _maxDiameterToWidth,
        doctorsRoom / (_doctorsWidth * _doctorsAspect),
      ].reduce(math.min),
    );
    // On a tall phone the width stops the circle growing: the doctors stay
    // under the headline and more of the circle shows, its teal running on
    // to the bottom. On a short one they may tuck under it a little.
    final doctorsTop = math.min(_gapAboveDoctors, height - diameter * fill);
    final circleTop = doctorsTop + diameter * _circleBelowDoctors;
    final circleDiameter = math.max(diameter, width * _minCircleToWidth);
    final doctorsWidth = diameter * _doctorsWidth;
    final feet = doctorsTop + doctorsWidth * _doctorsAspect;
    // Centred in the teal between the feet and the bottom edge.
    final buttonTop = feet +
        math.max(_minGapAroundButton, (height - feet - buttonHeight) / 2);

    return ClipRect(
      child: Stack(
        children: [
          Positioned(
            top: circleTop,
            bottom: 0,
            left: (width - circleDiameter) / 2,
            width: circleDiameter,
            child: ClipPath(
              clipper: _DomeClipper(circleDiameter / 2),
              child: const ColoredBox(color: AppTheme.landingTeal),
            ),
          ),
          Positioned(
            top: doctorsTop,
            left: (width - doctorsWidth) / 2,
            width: doctorsWidth,
            child: Image.asset('assets/doctors.png', fit: BoxFit.fitWidth),
          ),
          Positioned(
            top: buttonTop,
            left: 0,
            right: 0,
            child: Center(child: _GetStartedButton(scale: buttonScale)),
          ),
        ],
      ),
    );
  }
}

// ─── Get Started button ───────────────────────────────────────────────────────

/// Slide-to-start: a solid aqua pill inside a wider translucent track that
/// ends in an arrow. Dragging the pill to the end opens Login; letting go
/// early springs it back. A tap plays the same slide, so a click still works.
/// Designed at 365 × 58; [scale] resizes it with the hero.
class _GetStartedButton extends StatefulWidget {
  const _GetStartedButton({this.scale = 1});
  final double scale;

  /// Its size at a scale of 1.
  static const double width = 365;
  static const double height = 58;

  @override
  State<_GetStartedButton> createState() => _GetStartedButtonState();
}

class _GetStartedButtonState extends State<_GetStartedButton>
    with SingleTickerProviderStateMixin {
  /// 0 = pill at the start of the track, 1 = pill at the end.
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  /// Past this fraction of the track, letting go completes the slide.
  static const double _completeAt = 0.6;

  bool _completing = false;

  double get _trackWidth => 365 * widget.scale;
  double get _pillWidth => 180 * widget.scale;
  // Less the track's 1px border on each side, so the pill stops inside it.
  double get _travel => _trackWidth - _pillWidth - 2;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_completing) return;
    _slide.value += details.primaryDelta! / _travel;
  }

  void _onDragEnd(DragEndDetails details) {
    if (_completing) return;
    final flung = details.primaryVelocity! > 800;
    if (flung || _slide.value >= _completeAt) {
      _complete();
    } else {
      _slide.animateBack(0, curve: Curves.easeOutBack);
    }
  }

  Future<void> _complete() async {
    if (_completing) return;
    _completing = true;
    await _slide.animateTo(1, curve: Curves.easeOut);
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    final height = _GetStartedButton.height * scale;
    final radius = BorderRadius.circular(height / 2);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _complete,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: Container(
          width: _trackWidth,
          height: height,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: radius,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ),
          child: AnimatedBuilder(
            animation: _slide,
            builder: (context, _) {
              final t = _slide.value;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Arrow fades as the pill reaches it.
                  Positioned(
                    right: 22 * scale,
                    child: Opacity(
                      opacity: (1 - t).clamp(0.0, 1.0),
                      child: Icon(
                        Icons.east,
                        color: Colors.white,
                        size: 30 * scale,
                      ),
                    ),
                  ),
                  Positioned(
                    left: t * _travel,
                    child: Container(
                      width: _pillWidth,
                      height: height,
                      decoration: BoxDecoration(
                        color: AppTheme.landingAqua,
                        borderRadius: radius,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Get Started',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24 * scale,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
