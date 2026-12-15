import 'package:flutter/material.dart';

/// The look both dashboards share, from the doctor's design: the page sits on
/// one pale teal panel with rounded corners, white cards inside it, a large
/// light greeting, and a yellow bar for the one thing waiting on the user.
abstract final class DashboardFrame {
  static const Color panel = Color(0xFFE3F5F6);
  static const Color muted = Color(0xFF7C8B8D);

  /// Around the panel: clear of the top bar, and in from the window's edges.
  static EdgeInsets outerPadding({required bool compact}) => compact
      ? const EdgeInsets.fromLTRB(8, 0, 8, 8)
      : const EdgeInsets.fromLTRB(31, 0, 38, 26);

  /// Inside the panel, round its contents.
  static EdgeInsets innerPadding({required bool compact}) => compact
      ? const EdgeInsets.fromLTRB(14, 20, 14, 14)
      : const EdgeInsets.fromLTRB(25, 32, 33, 18);

  static BoxDecoration get panelDecoration => BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(32),
      );

  /// "Monday, 14th December", over the greeting.
  static const TextStyle dateStyle = TextStyle(fontSize: 17, color: muted);

  /// "Good Evening Dr. Thabo Nkosi".
  static const TextStyle greetingStyle = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w400,
    color: Colors.black,
    height: 1.2,
  );

  /// A list page's name, "Manage Orders", in the greeting's light weight.
  static const TextStyle pageTitleStyle = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w400,
    color: Colors.black,
    height: 1.2,
  );

  /// The line under a page's name saying what the page is for.
  static const TextStyle pageSubtitleStyle =
      TextStyle(fontSize: 15, color: muted);
}

/// The yellow bar over a dashboard's right side: what is waiting on the user,
/// opening the page where it is dealt with.
class DashboardAlertBar extends StatelessWidget {
  const DashboardAlertBar({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  static const Color _ink = Color(0xFF8A7A00);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF2EE7A),
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 26,
          constraints: const BoxConstraints(minWidth: 300, maxWidth: 400),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_rounded,
                  size: 18, color: Color(0xFFFFA51E)),
              const SizedBox(width: 12),
              Flexible(
                fit: FlexFit.tight,
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _ink),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, size: 16, color: _ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// A status as the doctor's tables show one: a tinted label with a dot.
/// [StatusChip.tone] gives the shared colours for what a status means;
/// [StatusChip.coloured] tints a page's own status colour the same way.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required StatusTone this.tone,
  }) : colour = null;

  /// [colour] stays the dot's; the label is a darker shade of it, to read.
  const StatusChip.coloured({
    super.key,
    required this.label,
    required Color this.colour,
  }) : tone = null;

  final String label;
  final StatusTone? tone;
  final Color? colour;

  (Color, Color, Color) get _colours {
    final c = colour;
    if (c != null) {
      return (
        c.withValues(alpha: 0.14),
        c,
        Color.lerp(c, Colors.black, 0.4)!,
      );
    }
    final (background, foreground) = switch (tone!) {
      StatusTone.waiting => (const Color(0xFFFFF1CC), const Color(0xFFB26A00)),
      StatusTone.active => (const Color(0xFFE0F4F5), const Color(0xFF2E9FA5)),
      StatusTone.done => (const Color(0xFFDDF5E6), const Color(0xFF1E8E4F)),
      StatusTone.problem => (const Color(0xFFFFE4E4), const Color(0xFFD10000)),
      StatusTone.closed => (const Color(0xFFF0F2F2), const Color(0xFF7C8B8D)),
    };
    return (background, foreground, foreground);
  }

  @override
  Widget build(BuildContext context) {
    final (background, dot, text) = _colours;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: text),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a status means, for its colour: waiting on the user, under way,
/// done well, gone wrong, or over.
enum StatusTone { waiting, active, done, problem, closed }
