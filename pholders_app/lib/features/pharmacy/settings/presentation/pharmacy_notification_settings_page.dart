import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/notifications/web_push_service.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/settings_shell.dart';
import '../../notifications/data/pharmacy_notifications_repository.dart';
import 'pharmacy_settings_frame.dart';

/// Which notifications the pharmacy gets, saved on the server
/// (/users/pharmacy/notifications/settings), and whether this browser shows
/// them as system notifications.
///
/// It used to be a mock: a delivery dropdown, sound and popup switches and
/// quiet hours that saved nothing, and the page was not routed.
class PharmacyNotificationSettingsPage extends StatefulWidget {
  const PharmacyNotificationSettingsPage(
      {super.key, this.repository, this.push});

  final PharmacyNotificationsRepository? repository;
  final WebPushService? push;

  @override
  State<PharmacyNotificationSettingsPage> createState() =>
      _PharmacyNotificationSettingsPageState();
}

class _PharmacyNotificationSettingsPageState
    extends State<PharmacyNotificationSettingsPage> {
  static const Color _teal = Color(0xFF309CA3);
  static const Color _tealBorder = Color(0xFF6DD0D8);
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);
  static const Color _fieldBg = Color(0xFFE8F8F8);

  late final PharmacyNotificationsRepository _repo =
      widget.repository ?? sl<PharmacyNotificationsRepository>();
  late final WebPushService? _push = widget.push ??
      (sl.isRegistered<WebPushService>() ? sl<WebPushService>() : null);

  Map<String, bool>? _prefs;
  bool _loading = true;
  String? _error;

  /// The server has no settings yet (it answered 404): said plainly rather
  /// than as a failure to retry.
  bool _unavailable = false;

  /// Kinds being saved, held still until the server answers.
  final _saving = <String>{};

  WebPushStatus? _pushStatus;
  bool _pushBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
    final push = _push;
    if (push == null) {
      _pushStatus = WebPushStatus.unsupported;
    } else {
      push.status().then((s) {
        if (mounted) setState(() => _pushStatus = s);
      });
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _unavailable = false;
    });
    try {
      final prefs = await _repo.fetchSettings();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _unavailable = e.statusCode == 404;
        _error = e.message;
      });
    }
  }

  /// Saves one choice as soon as it is made, and puts it back if the server
  /// refuses.
  Future<void> _set(String key, String label, bool on) async {
    final before = _prefs!;
    setState(() {
      _prefs = {...before, key: on};
      _saving.add(key);
    });
    try {
      final saved = await _repo.saveSettings({key: on});
      if (!mounted) return;
      setState(() => _prefs = saved);
      AppFeedback.success(
          context, on ? '$label notifications are on' : '$label notifications are off');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _prefs = before);
      AppFeedback.error(context, e, title: 'Could not save that');
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  Future<void> _setPush(bool on) async {
    final push = _push;
    if (push == null) return;
    setState(() => _pushBusy = true);
    WebPushStatus status;
    if (on) {
      status = await push.enable();
    } else {
      await push.disable();
      status = await push.status();
    }
    if (!mounted) return;
    setState(() {
      _pushBusy = false;
      _pushStatus = status;
    });
    if (on && status == WebPushStatus.off) {
      AppFeedback.error(
          context,
          _push?.registrationError ??
              'Browser notifications could not be switched on. Check that '
                  'this browser allows notifications for Pholders, then try '
                  'again.',
          title: 'Notifications not switched on');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PharmacySettingsLayout(
      selectedItemId: 'notification_settings',
      child: pharmacySettingsCard(
        context,
        title: 'Notification Settings',
        children: [
          const Text(
            'Each choice is saved as soon as you make it.',
            style: TextStyle(fontSize: 12, color: _textMuted),
          ),
          const SizedBox(height: 20),
          _sectionTitle('Notify me about'),
          const SizedBox(height: 12),
          _buildKinds(),
          const SizedBox(height: 24),
          _sectionTitle('This browser'),
          const SizedBox(height: 12),
          _buildPush(),
          const SizedBox(height: 24),
          _sectionTitle('Your notifications'),
          const SizedBox(height: 12),
          _buildInboxLink(),
        ],
      ),
    );
  }

  Widget _buildKinds() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: LogoLoader(size: 48)),
      );
    }
    final prefs = _prefs;
    if (prefs == null) {
      return _note(
        key: const ValueKey('notification-settings-error'),
        text: _unavailable
            ? 'Choosing which notifications you get is not available on this '
                'server yet. You get all of them until it is.'
            : 'Your notification settings could not be loaded. ${_error ?? ''}',
        action: _unavailable ? null : ('Try again', _load),
      );
    }
    return Column(
      children: [
        for (final (key, label, detail) in pharmacyNotificationKinds)
          _switchRow(
            label,
            detail,
            prefs[key] ?? true,
            _saving.contains(key) ? null : (on) => _set(key, label, on),
            key: ValueKey('notify-$key'),
          ),
      ],
    );
  }

  Widget _buildPush() {
    final status = _pushStatus;
    final push = _push;
    final detail = switch (status) {
      null => 'Checking this browser…',
      WebPushStatus.notConfigured =>
        'Browser notifications are not set up for PHolders yet.',
      WebPushStatus.unsupported =>
        'This browser cannot show notifications, or something on it (such '
            'as an ad blocker) is stopping them.',
      WebPushStatus.blocked =>
        'Notifications are blocked for this site. Allow them in the '
            "browser's site settings (the icon left of the address), then "
            'come back to this page.',
      WebPushStatus.off when push?.registrationError != null =>
        'This browser could not be registered for notifications: '
            '${push!.registrationError}',
      WebPushStatus.off || WebPushStatus.on =>
        'Get each notification on this computer as it happens, even with '
            'PHolders closed, while the browser is open and online.',
    };
    final usable = status == WebPushStatus.off || status == WebPushStatus.on;
    return _switchRow(
      'Notifications in this browser',
      detail,
      status == WebPushStatus.on,
      usable && !_pushBusy ? _setPush : null,
      key: const ValueKey('browser-notifications'),
    );
  }

  Widget _buildInboxLink() {
    return _note(
      text: 'Every notification you have been sent, newest first.',
      icon: Icons.inbox_outlined,
      action: (
        'View notifications',
        () => context.go(AppRoutes.pharmacyNotifications),
      ),
    );
  }

  /// A pale box with a line of text, and a button if there is something to
  /// do.
  Widget _note({
    Key? key,
    required String text,
    IconData? icon,
    (String, VoidCallback)? action,
  }) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tealBorder),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: _teal, size: 20),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, color: _textMuted),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 12),
            InkWell(
              onTap: action.$2,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _teal,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  action.$1,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => SettingsSectionTitle(title);

  Widget _switchRow(
    String label,
    String subtitle,
    bool value,
    ValueChanged<bool>? onChanged, {
    Key? key,
  }) {
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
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
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: _teal,
          ),
        ],
      ),
    );
  }
}
