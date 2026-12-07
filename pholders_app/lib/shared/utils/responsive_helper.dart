import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Utility class for determining the current responsive breakpoint.
///
/// Usage:
/// ```dart
/// if (ResponsiveHelper.isDesktop(context)) { ... }
/// ```
class ResponsiveHelper {
  ResponsiveHelper._();

  /// Returns true when the viewport width is below [AppTheme.mobileBreakpoint].
  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppTheme.mobileBreakpoint;

  /// Returns true when the viewport width is between mobile and desktop.
  static bool isTablet(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= AppTheme.mobileBreakpoint &&
        width < AppTheme.desktopBreakpoint;
  }

  /// Returns true when the viewport width is at or above [AppTheme.desktopBreakpoint].
  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppTheme.desktopBreakpoint;

  // ─── Pages drawn to fill a desktop window ──────────────────────────────────
  //
  // Most signed-in pages are a header (title, search, tabs) over a body that
  // takes the rest of the window and scrolls itself. On a phone the header
  // alone can be taller than the screen, which left the body a negative
  // height. There the page scrolls as a whole instead, and the body gets a
  // box of its own about a screen high to scroll in.

  /// [column] as it is on a desktop, or scrolling as a whole on a phone.
  static Widget scrollOnPhone(BuildContext context, Widget column) =>
      isMobile(context) ? SingleChildScrollView(child: column) : column;

  /// [child] filling the rest of the column on a desktop; on a phone, where
  /// the column scrolls ([scrollOnPhone]), a box nearly a screen high.
  static Widget fill(BuildContext context, Widget child, {int flex = 1}) {
    if (!isMobile(context)) return Expanded(flex: flex, child: child);
    final height = MediaQuery.sizeOf(context).height;
    return SizedBox(height: math.max(420, height * 0.8), child: child);
  }

  /// A table drawn for a desktop's width. On a phone it keeps [width] and
  /// scrolls sideways, so its columns keep their room and stay lined up with
  /// their headings, rather than being squeezed until the rows break.
  static Widget tableOnPhone(BuildContext context, Widget table,
      {double width = 760}) {
    if (!isMobile(context)) return table;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: width, child: table),
    );
  }

  /// The white margin round a page's pale panel: the design's on a desktop,
  /// slim on a phone.
  static EdgeInsets pageMargin(BuildContext context) => isMobile(context)
      ? const EdgeInsets.fromLTRB(8, 0, 8, 12)
      : const EdgeInsets.fromLTRB(31, 0, 38, 26);

  /// The padding inside a page's pale panel.
  static EdgeInsets panelPadding(BuildContext context) => isMobile(context)
      ? const EdgeInsets.fromLTRB(14, 18, 14, 14)
      : const EdgeInsets.fromLTRB(33, 30, 33, 22);
}

/// A drop-in for a [Row] of fields or cards side by side: a row on a desktop,
/// one under the other on a phone, where two or more across leave each too
/// narrow to read or overflow outright.
///
/// Takes the same children as the row it replaces. On a phone an [Expanded]
/// or [Flexible] gives up its child at full width, and a gap ([SizedBox] with
/// only a width) becomes [gap] of height.
class StackOnPhone extends StatelessWidget {
  const StackOnPhone({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.gap = 14,
  });

  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (!ResponsiveHelper.isMobile(context)) {
      return Row(
        crossAxisAlignment: crossAxisAlignment,
        mainAxisAlignment: mainAxisAlignment,
        children: children,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final child in children)
          if (child is Flexible)
            child.child
          else if (child is SizedBox && child.child == null && child.height == null)
            SizedBox(height: gap)
          else if (child is Spacer)
            SizedBox(height: gap)
          else
            child,
      ],
    );
  }
}
