import 'package:flutter/material.dart';

/// The app's loader: the PHolders logo with a teal ring turning around it.
///
/// Used by the splash screen and wherever a page waits for its data. Small
/// spinners inside buttons stay plain [CircularProgressIndicator]s: a logo
/// does not fit in a 16px slot. web/index.html draws the same loader in CSS
/// before Flutter starts, so the hand-over does not jump.
class LogoLoader extends StatelessWidget {
  const LogoLoader({super.key, this.size = 64, this.label});

  /// The ring's outer diameter; the logo sits inside at a little over half.
  final double size;

  /// Optional words under the loader, such as "Loading orders...".
  final String? label;

  static const Color ringColor = Color(0xFF309CA3);
  static const Color trackColor = Color(0xFFDDF1F2);

  @override
  Widget build(BuildContext context) {
    final stroke = (size / 22).clamp(2.0, 5.0);
    final loader = Semantics(
      label: label ?? 'Loading',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                strokeWidth: stroke,
                color: ringColor,
                backgroundColor: trackColor,
                strokeCap: StrokeCap.round,
              ),
            ),
            Image.asset(
              'assets/PHolders-icon.png',
              width: size * 0.56,
              height: size * 0.56,
              fit: BoxFit.contain,
            ),
          ],
        ),
      ),
    );
    final text = label;
    if (text == null) return loader;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        loader,
        const SizedBox(height: 14),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
        ),
      ],
    );
  }
}
