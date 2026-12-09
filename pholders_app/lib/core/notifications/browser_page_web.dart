import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// True while the user is looking at this tab: the window is focused and the
/// tab is the one shown.
bool pageHasFocus() => web.document.hasFocus();

/// A system notification from the page, for a push that arrives while a
/// PHolders tab is open but the user is in another window. (With no tab in
/// front, the service worker shows it instead.)
void showSystemNotification(
  String title,
  String body, {
  required void Function() onClick,
}) {
  if (web.Notification.permission != 'granted') return;
  final n = web.Notification(
    title,
    web.NotificationOptions(body: body, icon: '/icons/Icon-192.png'),
  );
  n.onclick = ((web.Event _) {
    web.window.focus();
    n.close();
    onClick();
  }).toJS;
}

const _optedOutKey = 'pholders.push.optedOut';
const _promptDismissedKey = 'pholders.push.promptDismissedAt';

/// When the user last answered "Not now" to the sign-in prompt, kept so it
/// is not asked again at every sign-in.
DateTime? get pushPromptDismissedAt {
  try {
    final ms = int.tryParse(
        web.window.localStorage.getItem(_promptDismissedKey) ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  } catch (_) {
    return null;
  }
}

set pushPromptDismissedAt(DateTime? value) {
  try {
    if (value == null) {
      web.window.localStorage.removeItem(_promptDismissedKey);
    } else {
      web.window.localStorage
          .setItem(_promptDismissedKey, '${value.millisecondsSinceEpoch}');
    }
  } catch (_) {
    // Storage blocked: asked again next time.
  }
}

/// Whether the user switched browser notifications off on this device. Kept
/// so signing in again does not quietly switch them back on.
bool get pushOptedOut {
  try {
    return web.window.localStorage.getItem(_optedOutKey) == '1';
  } catch (_) {
    return false;
  }
}

set pushOptedOut(bool value) {
  try {
    if (value) {
      web.window.localStorage.setItem(_optedOutKey, '1');
    } else {
      web.window.localStorage.removeItem(_optedOutKey);
    }
  } catch (_) {
    // Storage blocked: the choice lasts this session only.
  }
}
