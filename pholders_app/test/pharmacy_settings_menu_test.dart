import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pholders_app/core/routing/app_routes.dart';
import 'package:pholders_app/features/pharmacy/settings/presentation/pharmacy_settings_page.dart';
import 'package:pholders_app/shared/pages/linked_services_page.dart';
import 'package:pholders_app/shared/widgets/settings_panel_layout.dart';
import 'package:pholders_app/shared/widgets/settings_sidebar.dart';

/// The pharmacy's settings used the doctor's menu: fees, security and support
/// pages that went nowhere, and no way to reach Pharmacy Details.
void main() {
  Future<void> show(WidgetTester tester, String start, {double width = 1440}) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The test font draws every letter as a wide block; a service tile
    // overflows here though not in a browser.
    final reportError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (!details.toString().contains('overflowed')) reportError?.call(details);
    };
    addTearDown(() => FlutterError.onError = reportError);
    final router = GoRouter(initialLocation: start, routes: [
      GoRoute(path: AppRoutes.pharmacySettings, builder: (_, __) => const PharmacySettingsPage()),
      GoRoute(path: AppRoutes.pharmacySettingsLinkedServices, builder: (_, __) => const LinkedServicesPage()),
      for (final (path, text) in [
        (AppRoutes.pharmacySettingsPersonalInfo, 'Personal page'),
        (AppRoutes.pharmacySettingsPharmacyDetails, 'Details page'),
        (AppRoutes.pharmacySettingsProfessional, 'Hours page'),
        (AppRoutes.pharmacySettingsNotifications, 'Notification settings page'),
        (AppRoutes.pharmacyNotifications, 'Inbox page'),
      ])
        GoRoute(path: path, builder: (_, __) => Scaffold(body: Text(text))),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets('the menu lists only pharmacy pages', (tester) async {
    await show(tester, AppRoutes.pharmacySettings);
    // A second sidebar beside the page, not a panel around both.
    expect(find.byType(SettingsSidebar), findsOneWidget);
    expect(find.byType(SettingsPanelLayout), findsNothing);
    // Every section starts open, so no page is hidden.
    for (final label in [
      'Personal Information',
      'Pharmacy Details',
      'Hours and Services',
      'Notification Settings',
      'Notification Centre',
      'Linked Services',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    for (final label in [
      'Fees Setup',
      'Security',
      'Security Settings',
      'Support & Legal',
      'Help Center',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }
  });

  for (final (label, page) in [
    ('Personal Information', 'Personal page'),
    ('Notification Centre', 'Inbox page'),
  ]) {
    testWidgets('$label in the menu opens its page', (tester) async {
      await show(tester, AppRoutes.pharmacySettings);
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(find.text(page), findsOneWidget);
    });
  }

  testWidgets('Pharmacy Details can be reached from the menu', (tester) async {
    await show(tester, AppRoutes.pharmacySettings);
    // The first match is the menu's; the second is the shortcut card.
    await tester.tap(find.text('Pharmacy Details').first);
    await tester.pumpAndSettle();
    expect(find.text('Details page'), findsOneWidget);
  });

  testWidgets('a shortcut opens its page', (tester) async {
    await show(tester, AppRoutes.pharmacySettings);
    await tester.tap(find.byKey(const ValueKey('settings-link-hours')));
    await tester.pumpAndSettle();
    expect(find.text('Hours page'), findsOneWidget);
  });

  testWidgets('Linked Services shows the pharmacy menu', (tester) async {
    await show(tester, AppRoutes.pharmacySettingsLinkedServices);
    expect(find.byKey(const ValueKey('pharmacy-settings-menu')), findsOneWidget);
    expect(find.text('Pharmacy Details'), findsOneWidget);
    expect(find.text('Fees Setup'), findsNothing);
    expect(find.text('Manage Integrations'), findsNothing);
  });

  testWidgets('a section closes and opens again', (tester) async {
    await show(tester, AppRoutes.pharmacySettings);
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notification Centre'), findsNothing);
    expect(find.text('Personal Information'), findsOneWidget);
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notification Centre'), findsOneWidget);
  });

  testWidgets('on a phone the settings home is the menu', (tester) async {
    await show(tester, AppRoutes.pharmacySettings, width: 380);
    expect(find.text('Pharmacy Details'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-link-hours')), findsNothing);
    await tester.tap(find.text('Hours and Services'));
    await tester.pumpAndSettle();
    expect(find.text('Hours page'), findsOneWidget);
  });
}
