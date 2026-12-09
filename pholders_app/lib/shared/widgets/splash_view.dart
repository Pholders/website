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

  @override
  Widget build(BuildContext context) {
    return const Material(
      color: Colors.white,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LogoLoader(size: 150),
            SizedBox(height: 28),
            Text(
              'PHOLDERS',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                color: Color(0xFF309CA3),
                letterSpacing: 4,
              ),
            ),
            SizedBox(height: 8),
            Text(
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
