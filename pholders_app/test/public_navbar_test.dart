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

  for (final width in [320.0, 390.0]) {
    testWidgets('at ${width.toInt()}px the button is in the menu, not the bar',
        (tester) async {
      await show(tester, Size(width, 800));
      expect(find.text('Signup'), findsNothing);

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('public-menu-signup')));
      await tester.pumpAndSettle();
      expect(find.text('Page register'), findsOneWidget);
    });
  }

  for (final size in const [Size(820, 1180), Size(1000, 760), Size(1032, 1376)]) {
    testWidgets(
        'a ${size.width.toInt()}x${size.height.toInt()} tablet has the button '
        'in the menu, not the bar', (tester) async {
      await show(tester, size);
      expect(find.text('Signup'), findsNothing);
      expect(find.byTooltip('Menu'), findsOneWidget);

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('public-menu-login')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('public-menu-signup')));
      await tester.pumpAndSettle();
      expect(find.text('Page register'), findsOneWidget);
    });
  }

  testWidgets('a landscape 1366 screen keeps the desktop bar', (tester) async {
    await show(tester, const Size(1366, 1024));
    expect(find.text('Signup'), findsOneWidget);
    expect(find.byTooltip('Menu'), findsNothing);
  });

  testWidgets('the menu has Home, help, and a way to sign in',
      (tester) async {
    await show(tester, const Size(390, 800));
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Need a hand?'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('public-menu-login')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('public-side-menu')), findsNothing);
  });

  testWidgets('the menu slides in from the side and closes again',
      (tester) async {
    await show(tester, const Size(390, 800));
    final menu = find.byKey(const ValueKey('public-side-menu'));
    expect(menu, findsNothing);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pump(const Duration(milliseconds: 100));
    // Part way in: still off to the right of where it ends up.
    final partWay = tester.getTopLeft(menu).dx;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(menu).dx, lessThan(partWay));
    expect(tester.getTopRight(menu).dx, 390);

    await tester.tap(find.byTooltip('Close menu'));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);

    // Tapping the dimmed page beside it closes it too.
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 400));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
  });

  testWidgets('a desktop shows the links in the bar, with no menu',
      (tester) async {
    await show(tester, const Size(1440, 900));
    expect(find.byTooltip('Menu'), findsNothing);
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('Page about'), findsOneWidget);
  });
}
