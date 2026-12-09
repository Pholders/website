import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_routes.dart';
import 'pharmacy_settings_frame.dart';

/// The pharmacy's settings home: the settings frame with nothing chosen yet,
/// and shortcuts to the pages used most. On a phone it is the menu alone.
class PharmacySettingsPage extends StatelessWidget {
  const PharmacySettingsPage({super.key});

  static const Color _teal = Color(0xFF309CA3);
  static const Color _tealBorder = Color(0xFF6DD0D8);
  static const Color _bgLight = Color(0xFFE8F8F8);
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);

  @override
  Widget build(BuildContext context) {
    return PharmacySettingsLayout(
      selectedItemId: '',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(30, 26, 30, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose a setting',
              style: TextStyle(fontSize: 20, color: Colors.black),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pick a page from the menu on the left, or jump straight to one '
              'of these.',
              style: TextStyle(fontSize: 14, color: _textMuted),
            ),
            const SizedBox(height: 28),
            _quickLink(
              context,
              key: 'settings-link-details',
              icon: Icons.storefront_outlined,
              label: 'Pharmacy Details',
              subtitle: 'Your pharmacy name and address',
              route: AppRoutes.pharmacySettingsPharmacyDetails,
            ),
            _quickLink(
              context,
              key: 'settings-link-hours',
              icon: Icons.schedule_outlined,
              label: 'Hours and Services',
              subtitle: 'When you are open, and whether you deliver',
              route: AppRoutes.pharmacySettingsProfessional,
            ),
            _quickLink(
              context,
              key: 'settings-link-notifications',
              icon: Icons.notifications_active_outlined,
              label: 'Notification Settings',
              subtitle: 'Which orders, claims and alerts you are told about',
              route: AppRoutes.pharmacySettingsNotifications,
            ),
            _quickLink(
              context,
              key: 'settings-link-linked',
              icon: Icons.cable_outlined,
              label: 'Linked Services',
              subtitle: 'Connect medical aid, calendar and payment services',
              route: AppRoutes.pharmacySettingsLinkedServices,
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickLink(
    BuildContext context, {
    required String key,
    required IconData icon,
    required String label,
    required String subtitle,
    required String route,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        key: ValueKey(key),
        onTap: () => context.go(route),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _bgLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _tealBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0x33309CA3),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: _teal),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: _textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
