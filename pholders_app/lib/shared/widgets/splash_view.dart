import 'package:flutter/material.dart';

import 'logo_loader.dart';

/// The splash screen's content: the logo in its spinning ring, the name and
/// the tagline, on white.
///
/// Shown by [SplashPage] at "/", and by [SplashGate] as the loader while a
/// signed-in session fetches what its first page needs. web/index.html draws
/// the same thing before Flutter has started.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  /// Narrower than this, the loader and the name are drawn smaller. The
  /// same width as the @media rule in web/index.html.
  static const double phoneWidth = 600;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < phoneWidth;
    return Material(
      color: Colors.white,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LogoLoader(size: phone ? 96 : 150),
            SizedBox(height: phone ? 20 : 28),
            Text(
              'PHOLDERS',
              style: TextStyle(
                fontSize: phone ? 24 : 32,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF309CA3),
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'HEALTHCARE THAT WORKS FOR YOU',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFFFF181C),
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
