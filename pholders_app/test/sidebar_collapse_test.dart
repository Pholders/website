import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/core/routing/app_routes.dart';
import 'package:pholders_app/shared/theme/app_theme.dart';
import 'package:pholders_app/shared/utils/local_prefs.dart';
import 'package:pholders_app/shared/widgets/app_sidebar.dart';
import 'package:pholders_app/shared/widgets/pharmacy_sidebar.dart';
import 'package:pholders_app/shared/widgets/shell_layout.dart';
import 'package:redux/redux.dart';

/// Both sidebars folded to icons on every settings page, and had no way to
/// fold or unfold them by hand.
void main() {
  // The choice is kept between visits: start each test without one.
  setUp(() {
    for (final role in ['pharmacy', 'doctor']) {
      writeLocalPref(ShellLayout.sidebarCollapsedKeyFor(role), null);
    }
  });

  Future<GoRouter> show(WidgetTester tester, String start,
      {double width = 1440}) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reportError = FlutterError.onError;
    FlutterError.onError = (details) {
      // The test font draws every letter as a wide block.
      if (!details.toString().contains('overflowed')) reportError?.call(details);
    };
    addTearDown(() => FlutterError.onError = reportError);
    final store = Store<AppState>(appReducer, initialState: AppState.initial());
    final router = GoRouter(initialLocation: start, routes: [
      ShellRoute(
        builder: (_, __, child) => ShellLayout(role: 'pharmacy', child: child),
        routes: [
          for (final path in [
            AppRoutes.pharmacyDashboard,
            AppRoutes.pharmacySettings,
            AppRoutes.pharmacySettingsPharmacyDetails,
          ])
            GoRoute(path: path, builder: (_, __) => Text('page $path')),
        ],
      ),
      ShellRoute(
        builder: (_, __, child) => ShellLayout(role: 'doctor', child: child),
        routes: [
          for (final path in [
            AppRoutes.doctorDashboard,
            AppRoutes.doctorSettings,
          ])
            GoRoute(path: path, builder: (_, __) => Text('page $path')),
        ],
      ),
    ]);
    await tester.pumpWidget(StoreProvider(
        store: store, child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    return router;
  }

  double sidebarWidth(WidgetTester tester) =>
      tester.getSize(find.byType(PharmacySidebar)).width;

  final toggle = find.byKey(const ValueKey('sidebar-collapse'));

  testWidgets('settings keep the sidebar expanded', (tester) async {
    await show(tester, AppRoutes.pharmacySettings);
    expect(sidebarWidth(tester), AppTheme.sidebarWidth);
    expect(find.text('Settings'), findsWidgets);
  });

  testWidgets('the button collapses it, and expands it again',
      (tester) async {
    await show(tester, AppRoutes.pharmacySettingsPharmacyDetails);
    expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(sidebarWidth(tester), AppTheme.sidebarRailWidth);
    expect(find.byTooltip('Expand sidebar'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(sidebarWidth(tester), AppTheme.sidebarWidth);
  });

  testWidgets('the choice stays while moving between pages', (tester) async {
    final router = await show(tester, AppRoutes.pharmacyDashboard);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    router.go(AppRoutes.pharmacySettings);
    await tester.pumpAndSettle();
    expect(sidebarWidth(tester), AppTheme.sidebarRailWidth);
  });

  testWidgets('the choice holds after a reload', (tester) async {
    await show(tester, AppRoutes.pharmacySettings);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    // A reload: the whole app built again from nothing.
    await tester.pumpWidget(const SizedBox());
    await show(tester, AppRoutes.pharmacySettings);
    expect(sidebarWidth(tester), AppTheme.sidebarRailWidth);

    // And expanding it again holds too.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await show(tester, AppRoutes.pharmacyDashboard);
    expect(sidebarWidth(tester), AppTheme.sidebarWidth);
  });

  testWidgets('a tablet expanded by hand stays expanded after a reload',
      (tester) async {
    await show(tester, AppRoutes.pharmacyDashboard, width: 900);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await show(tester, AppRoutes.pharmacyDashboard, width: 900);
    expect(sidebarWidth(tester), AppTheme.sidebarWidth);
  });

  testWidgets('on a tablet it starts as icons and can be expanded',
      (tester) async {
    await show(tester, AppRoutes.pharmacySettings, width: 900);
    expect(sidebarWidth(tester), AppTheme.sidebarRailWidth);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(sidebarWidth(tester), AppTheme.sidebarWidth);
  });

  testWidgets("the phone's drawer has no collapse button", (tester) async {
    await show(tester, AppRoutes.pharmacyDashboard, width: 380);
    expect(find.byType(PharmacySidebar), findsNothing);
    expect(toggle, findsNothing);
  });

  group("the doctor's sidebar", () {
    double doctorWidth(WidgetTester tester) =>
        tester.getSize(find.byType(AppSidebar)).width;

    testWidgets('settings keep it expanded', (tester) async {
      await show(tester, AppRoutes.doctorSettings);
      expect(doctorWidth(tester), AppSidebar.expandedWidth);
    });

    testWidgets('the button collapses it, and expands it again',
        (tester) async {
      await show(tester, AppRoutes.doctorDashboard);
      expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(doctorWidth(tester), AppTheme.sidebarRailWidth);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(doctorWidth(tester), AppSidebar.expandedWidth);
    });

    testWidgets("the choice holds after a reload, apart from the pharmacy's",
        (tester) async {
      await show(tester, AppRoutes.doctorDashboard);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await show(tester, AppRoutes.doctorSettings);
      expect(doctorWidth(tester), AppTheme.sidebarRailWidth);

      // A pharmacy signing in on the same browser has its own choice.
      await tester.pumpWidget(const SizedBox());
      await show(tester, AppRoutes.pharmacyDashboard);
      expect(sidebarWidth(tester), AppTheme.sidebarWidth);
    });

    testWidgets("the phone's drawer has no collapse button", (tester) async {
      await show(tester, AppRoutes.doctorDashboard, width: 380);
      expect(find.byType(AppSidebar), findsNothing);
      expect(toggle, findsNothing);
    });
  });
}
