/// Not a browser: the page is never in front of anything.
bool pageHasFocus() => true;

/// Not a browser: nothing to show.
void showSystemNotification(
  String title,
  String body, {
  required void Function() onClick,
}) {}

bool _optedOut = false;

/// Whether the user switched browser notifications off on this device.
bool get pushOptedOut => _optedOut;
set pushOptedOut(bool value) => _optedOut = value;

DateTime? _promptDismissedAt;

/// When the user last answered "Not now" to the sign-in prompt.
DateTime? get pushPromptDismissedAt => _promptDismissedAt;
set pushPromptDismissedAt(DateTime? value) => _promptDismissedAt = value;
