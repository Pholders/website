import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pholders_app/shared/widgets/public_navbar.dart';

/// Below 1024px the bar used to show only its Login button, so on a phone or
/// tablet the Features, About, Services, How It Works and Contact pages could
/// not be reached at all.
void main() {
  Future<void> show(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/login', routes: [
      GoRoute(
        path: '/login',
        builder: (_, __) => const Scaffold(
          body: PublicNavbar(actionLabel: 'Signup', actionRoute: '/register'),
        ),
      ),
      for (final page in [
        'features',
        'about',
        'services',
        'how-it-works',
        'contact',
        'register',
      ])
        GoRoute(path: '/$page', builder: (_, __) => Text('Page $page')),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 820.0]) {
    testWidgets('at ${width.toInt()}px every page is in the menu',
        (tester) async {
      await show(tester, Size(width, 800));
      expect(find.text('Signup'), findsOneWidget);

      for (final (label, page) in [
        ('Features', 'features'),
        ('About', 'about'),
        ('Services', 'services'),
        ('How It Works', 'how-it-works'),
        ('Contact', 'contact'),
      ]) {
        final router = GoRouter.of(tester.element(find.byType(PublicNavbar)));
        await tester.tap(find.byTooltip('Menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(find.text('Page $page'), findsOneWidget, reason: label);
        router.go('/login');
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('a desktop shows the links in the bar, with no menu',
      (tester) async {
    await show(tester, const Size(1440, 900));
    expect(find.byTooltip('Menu'), findsNothing);
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('Page about'), findsOneWidget);
  });
}
