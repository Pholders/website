import 'package:web/web.dart' as web;

/// The value kept under [key] in this browser, or null.
String? readLocalPref(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    // Storage blocked (a private window, or site data turned off).
    return null;
  }
}

/// Keeps [value] under [key] in this browser; null forgets it.
void writeLocalPref(String key, String? value) {
  try {
    if (value == null) {
      web.window.localStorage.removeItem(key);
    } else {
      web.window.localStorage.setItem(key, value);
    }
  } catch (_) {
    // Storage blocked: the choice lasts until the page is reloaded.
  }
}
