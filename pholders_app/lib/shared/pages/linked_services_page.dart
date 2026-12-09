import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_routes.dart';
import '../../features/doctor/settings/presentation/settings_frame.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_settings_frame.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_shell.dart';

/// Linked Services settings page — used by both doctor and pharmacy.
///
/// It sits in the settings frame of whoever opened it, with their menu.
/// Shows Medical Aid, Calendar, Payments, and Communication integrations.
class LinkedServicesPage extends StatefulWidget {
  const LinkedServicesPage({super.key});

  @override
  State<LinkedServicesPage> createState() => _LinkedServicesPageState();
}

class _LinkedServicesPageState extends State<LinkedServicesPage> {
  // ─── Colors ──────────────────────────────────────────────────────────────
  static const Color _teal = Color(0xFF309CA3);
  static const Color _tealBorder = Color(0xFF6DD0D8);
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);

  // ─── Mock connection state ────────────────────────────────────────────────
  final Map<String, bool> _connected = {
    'discovery': true,
    'bonitas': false,
    'momentum': false,
    'google_calendar': false,
    'outlook_calendar': true,
    'paypal': false,
    'whatsapp': false,
  };

  @override
  Widget build(BuildContext context) {
    final pharmacy =
        GoRouterState.of(context).uri.path.startsWith('/pharmacy');
    final card = SettingsContentCard(
      title: 'Linked Services',
      framed: false,
      showEdit: false,
      padding: MediaQuery.sizeOf(context).width < AppTheme.mobileBreakpoint
          ? const EdgeInsets.fromLTRB(14, 14, 14, 18)
          : const EdgeInsets.fromLTRB(26, 22, 28, 26),
      onBack: () => _back(pharmacy),
      children: _sections(),
    );
    return pharmacy
        ? PharmacySettingsLayout(selectedItemId: 'linked_services', child: card)
        : DoctorSettingsLayout(selectedItemId: 'linked_services', child: card);
  }

  // The settings pages open this with go(), which leaves nothing underneath
  // to pop back to; pop() then crashed.
  void _back(bool pharmacy) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
          pharmacy ? AppRoutes.pharmacySettings : AppRoutes.doctorSettings);
    }
  }

  List<Widget> _sections() {
    return [
      _buildSection('Medical Aid', [
        const _ServiceItem(
          id: 'discovery',
          name: 'Discovery',
          subtitle: 'Last synced 2 hours ago',
          iconAsset: 'assets/discovery-icon.png',
        ),
        const _ServiceItem(
          id: 'bonitas',
          name: 'Bonitas',
          iconAsset: 'assets/bonitas-icon.png',
        ),
        const _ServiceItem(
          id: 'momentum',
          name: 'Momentum',
          iconAsset: 'assets/momentum-icon.png',
        ),
      ]),
      const SizedBox(height: 12),
      _buildSection('Calendar', [
        const _ServiceItem(
          id: 'google_calendar',
          name: 'Google Calendar',
          subtitle: 'Last synced 5 minutes ago',
          iconAsset: 'assets/google-calender-icon.png',
        ),
        const _ServiceItem(
          id: 'outlook_calendar',
          name: 'Outlook Calendar',
          subtitle: 'Last synced 5 minutes ago',
          iconAsset: 'assets/outlook-icon.png',
        ),
      ]),
      const SizedBox(height: 12),
      _buildSection('Payments', [
        const _ServiceItem(
          id: 'paypal',
          name: 'PayPal',
          subtitle: 'Last synced 4 hours ago',
          iconAsset: 'assets/paypal-icon.png',
        ),
      ]),
      const SizedBox(height: 12),
      _buildSection('Communication', [
        const _ServiceItem(
          id: 'whatsapp',
          name: 'WhatsApp Notifications',
          iconAsset: 'assets/whatsapp-icon.png',
        ),
      ]),
    ];
  }

  // ─── Section ─────────────────────────────────────────────────────────────
  Widget _buildSection(String title, List<_ServiceItem> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _textDark,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FEFF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            children: List.generate(
              items.length,
              (index) {
                return Column(
                  children: [
                    _buildServiceRow(items[index]),
                    if (index < items.length - 1)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        indent: 20,
                        endIndent: 20,
                        color: Color(0xFFE5E7EB),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildServiceRow(_ServiceItem item) {
    final isConnected = _connected[item.id] ?? false;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0x14309CA3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Image.asset(
              item.iconAsset,
              width: 20,
              height: 20,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _textDark,
                  ),
                ),
                if (item.subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.subtitle!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () => setState(() => _connected[item.id] = !isConnected),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: isConnected ? const Color(0x15309CA3) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isConnected ? _tealBorder : const Color(0xFFE5E7EB),
                ),
              ),
              child: Text(
                isConnected ? 'Disconnect' : 'Connect',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isConnected ? _teal : _textDark,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Data model ──────────────────────────────────────────────────────────────

class _ServiceItem {

  const _ServiceItem({
    required this.id,
    required this.name,
    this.subtitle,
    required this.iconAsset,
  });
  final String id;
  final String name;
  final String? subtitle;
  final String iconAsset;
}
