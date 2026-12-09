import 'package:flutter/material.dart';

import '../models/settings_menu_item.dart';
import '../theme/app_theme.dart';
import 'settings_sidebar.dart';

/// The settings frame, as in the design: on the white page, the pale rounded
/// panel titled "Settings", holding one white card on an aqua edge. The menu
/// is down the card's left and [child] fills the rest. The doctor and the
/// pharmacy each pass their own menu.
class SettingsPanelLayout extends StatelessWidget {
  const SettingsPanelLayout({
    super.key,
    required this.selectedItemId,
    required this.child,
    required this.onSelect,
    this.items,
  });

  final String selectedItemId;

  /// Opens the page for a menu item's id.
  final ValueChanged<String> onSelect;

  /// The menu's sections. Left out, it is the doctor's menu.
  final List<SettingsMenuItem>? items;

  /// The page's content. It is given a bounded height and should scroll
  /// itself, as [SettingsContentCard] does.
  final Widget child;

  static const _panelBg = Color(0xFFE3F5F6);
  static const _aqua = Color(0xFF6DD0D8);

  @override
  Widget build(BuildContext context) {
    // A phone has no room for the menu beside the page: the menu took 230px
    // and left the page about 26px. There the settings home is the menu, and
    // each page is shown on its own with its back arrow to the menu.
    final compact =
        MediaQuery.sizeOf(context).width < AppTheme.mobileBreakpoint;
    final menu = SettingsSidebar(
      embedded: true,
      selectedItemId: selectedItemId,
      items: items,
      onMenuItemSelected: onSelect,
    );
    final Widget body;
    if (!compact) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 230, child: menu),
          const VerticalDivider(
              width: 1, thickness: 1, color: Color(0xFFDDEBEC)),
          Expanded(child: child),
        ],
      );
    } else {
      body = selectedItemId.isEmpty ? menu : child;
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(12, 0, 12, 12)
            : const EdgeInsets.fromLTRB(31, 0, 38, 26),
        child: Container(
          padding: compact
              ? const EdgeInsets.fromLTRB(12, 16, 12, 12)
              : const EdgeInsets.fromLTRB(28, 24, 28, 28),
          decoration: BoxDecoration(
            color: _panelBg,
            borderRadius: BorderRadius.circular(compact ? 20 : 32),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Settings',
                  style: TextStyle(
                      fontSize: compact ? 24 : 30, color: Colors.black)),
              SizedBox(height: compact ? 12 : 20),
              Expanded(
                // The aqua shows down the left and along the bottom.
                child: Container(
                  padding: const EdgeInsets.only(left: 8, bottom: 8),
                  decoration: BoxDecoration(
                    color: _aqua,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: ColoredBox(color: Colors.white, child: body),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
