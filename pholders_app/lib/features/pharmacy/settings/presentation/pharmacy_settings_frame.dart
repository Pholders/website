import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../shared/models/settings_menu_item.dart';
import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/settings_sidebar.dart';
import '../../../../shared/widgets/settings_shell.dart';

/// The pharmacy's settings menu. Only pages a pharmacy has: the doctor's
/// menu showed it fees, security and support pages that went nowhere, and
/// left out Pharmacy Details.
const pharmacySettingsMenu = <SettingsMenuItem>[
  SettingsMenuItem(
    id: 'account',
    label: 'Account',
    icon: IconType.account,
    subItems: [
      SettingsSubMenuItem(
          id: 'personal_information', label: 'Personal Information'),
      SettingsSubMenuItem(id: 'pharmacy_details', label: 'Pharmacy Details'),
      SettingsSubMenuItem(id: 'professional', label: 'Hours and Services'),
    ],
  ),
  SettingsMenuItem(
    id: 'notifications',
    label: 'Notifications',
    icon: IconType.notifications,
    subItems: [
      SettingsSubMenuItem(
          id: 'notification_settings', label: 'Notification Settings'),
      SettingsSubMenuItem(
          id: 'notification_center', label: 'Notification Centre'),
    ],
  ),
  SettingsMenuItem(
    id: 'integrations',
    label: 'Integrations',
    icon: IconType.integrations,
    subItems: [
      SettingsSubMenuItem(id: 'linked_services', label: 'Linked Services'),
    ],
  ),
];

/// Where each item in the pharmacy's settings menu goes.
void openPharmacySetting(BuildContext context, String id) {
  final route = switch (id) {
    'personal_information' => AppRoutes.pharmacySettingsPersonalInfo,
    'pharmacy_details' => AppRoutes.pharmacySettingsPharmacyDetails,
    'professional' => AppRoutes.pharmacySettingsProfessional,
    'profile' => AppRoutes.pharmacySettingsProfile,
    'notification_settings' ||
    'preferences_notifications' =>
      AppRoutes.pharmacySettingsNotifications,
    'notification_center' => AppRoutes.pharmacyNotifications,
    'linked_services' => AppRoutes.pharmacySettingsLinkedServices,
    _ => null,
  };
  if (route != null) context.go(route);
}

/// The pharmacy's settings frame: the settings menu as a second sidebar,
/// beside the app's own, and the page placed straight on the white page
/// beside it, with no panel or card around it. [selectedItemId] is empty on
/// the settings home, which on a phone shows the menu alone; every other
/// page there is shown on its own, with its back arrow to the menu.
class PharmacySettingsLayout extends StatelessWidget {
  const PharmacySettingsLayout({
    super.key,
    required this.selectedItemId,
    required this.child,
  });

  final String selectedItemId;

  /// The page. It is given a bounded height and should scroll itself, as
  /// [SettingsContentCard] does.
  final Widget child;

  /// A line of text this long is still easy to read.
  static const _maxContentWidth = 920.0;

  @override
  Widget build(BuildContext context) {
    final menu = SettingsSidebar(
      key: const ValueKey('pharmacy-settings-menu'),
      items: pharmacySettingsMenu,
      selectedItemId: selectedItemId.isEmpty ? null : selectedItemId,
      onMenuItemSelected: (id) => openPharmacySetting(context, id),
    );
    final compact =
        MediaQuery.sizeOf(context).width < AppTheme.mobileBreakpoint;
    final Widget body;
    if (compact) {
      body = selectedItemId.isEmpty ? SizedBox.expand(child: menu) : child;
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          menu,
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: child,
              ),
            ),
          ),
        ],
      );
    }
    return Scaffold(backgroundColor: Colors.white, body: body);
  }
}

/// A pharmacy settings page's content: the round back arrow and title over a
/// rule, then [children], scrolling. [trailing] sits at the title's right.
Widget pharmacySettingsCard(
  BuildContext context, {
  required String title,
  required List<Widget> children,
  Widget? trailing,
  VoidCallback? onBack,
}) {
  return SettingsContentCard(
    title: title,
    framed: false,
    showEdit: false,
    trailing: trailing,
    padding: MediaQuery.sizeOf(context).width < AppTheme.mobileBreakpoint
        ? const EdgeInsets.fromLTRB(14, 14, 14, 18)
        : const EdgeInsets.fromLTRB(26, 22, 28, 26),
    onBack: onBack ?? () => context.go(AppRoutes.pharmacySettings),
    children: children,
  );
}
