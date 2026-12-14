import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import 'browser_page.dart';

/// Where browser notifications stand for this user in this browser.
enum WebPushStatus {
  /// No web push key in [DefaultFirebaseOptions.webPushVapidKey].
  notConfigured,

  /// The browser cannot do push, or Firebase did not start (an ad blocker).
  unsupported,

  /// The user refused permission; only the browser's site settings undo it.
  blocked,

  /// Allowed by the browser but not switched on here, or switched off.
  off,

  /// This browser is registered and gets the doctor's notifications.
  on,
}

/// Browser notifications for a signed-in doctor or pharmacy, through
/// Firebase Cloud Messaging.
///
/// The backend pushes every notification it puts in the user's
/// Notification Centre to each browser registered here. With no PHolders tab
/// in front, the service worker (web/firebase-messaging-sw.js) shows it as a
/// system notification. With one in front, [start]'s listener gets it: the
/// bell is refreshed, and a system notification is shown too if the user is
/// in another window.
class WebPushService {
  WebPushService(this._api);

  final ApiClient _api;

  /// Opens a page of the app: set by the app once the router exists.
  void Function(String path)? openPath;

  /// Called for each push that arrives while a tab is open, so the bell can
  /// catch up.
  final _received = StreamController<RemoteMessage>.broadcast();
  Stream<RemoteMessage> get received => _received.stream;

  /// This browser's token, as last sent to the backend.
  String? _token;

  /// Why this browser last failed to register, or null when it did not.
  /// Shown on the settings page, so a refusal from the server is not
  /// mistaken for notifications simply being off.
  String? get registrationError => _registrationError;
  String? _registrationError;

  /// Whose notifications: 'doctor' or 'pharmacy'. Each has its own
  /// /users/<role>/push-token and its own Notifications page.
  String _role = 'doctor';

  /// The role [_token] was registered under, so signing out unregisters it
  /// from the same place.
  String? _tokenRole;

  /// Called when someone signs in, before [syncIfAllowed] or [enable].
  void useRole(String role) {
    if (role == 'doctor' || role == 'pharmacy') _role = role;
  }

  /// Whose notifications this browser is set up for: 'doctor' or 'pharmacy'.
  String get role => _role;

  /// Set when someone has just signed in (not when a session is restored on
  /// reload), so the app can offer to switch notifications on once.
  bool _justSignedIn = false;

  void markSignedIn() => _justSignedIn = true;

  /// Whether someone has just signed in, cleared as it is read so the offer
  /// is made once per sign-in.
  bool takeSignedIn() {
    final value = _justSignedIn;
    _justSignedIn = false;
    return value;
  }

  /// After "Not now", the offer waits this long before it is made again.
  static const promptSnooze = Duration(days: 7);

  /// Whether to offer browser notifications: they can work here, the
  /// browser has not been asked yet (an answer either way is final, short of
  /// its site settings), the user has not switched them off, and has not
  /// said "Not now" lately.
  Future<bool> shouldAsk({DateTime? now}) async {
    if (DefaultFirebaseOptions.webPushVapidKey.isEmpty || pushOptedOut) {
      return false;
    }
    final dismissed = pushPromptDismissedAt;
    if (dismissed != null &&
        (now ?? DateTime.now()).difference(dismissed) < promptSnooze) {
      return false;
    }
    if (!await _supported()) return false;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.notDetermined;
  }

  /// The user said "Not now" to the offer.
  void snoozePrompt({DateTime? now}) =>
      pushPromptDismissedAt = now ?? DateTime.now();

  StreamSubscription<RemoteMessage>? _foreground;

  bool get _firebaseReady => Firebase.apps.isNotEmpty;

  Future<bool> _supported() async {
    if (!kIsWeb || !_firebaseReady) return false;
    try {
      return await FirebaseMessaging.instance.isSupported();
    } catch (_) {
      return false;
    }
  }

  /// Listens for pushes while a tab is open. Call once, after Firebase.
  Future<void> start() async {
    if (_foreground != null || !await _supported()) return;
    _foreground = FirebaseMessaging.onMessage.listen((message) {
      _received.add(message);
      final n = message.notification;
      if (n == null || pageHasFocus()) return;
      showSystemNotification(
        n.title ?? 'PHolders',
        n.body ?? '',
        onClick: () => openPath?.call(_linkOf(message, _role)),
      );
    });
  }

  /// The page a push is about. Only paths in this app.
  static String _linkOf(RemoteMessage message, String role) {
    final link = message.data['link'];
    return link is String && link.startsWith('/') && !link.startsWith('//')
        ? link
        : '/$role/notifications';
  }

  /// The longest a settings page waits to learn this browser's status.
  /// Past it the page says the browser cannot show notifications, rather
  /// than "Checking this browser…" for good.
  static const statusWait = Duration(seconds: 20);

  /// The longest to wait for the browser's notification token. The browser
  /// gives it only once its service worker is running, which can fail
  /// without an error, and then the wait never ends.
  static const tokenWait = Duration(seconds: 15);

  /// Whether this browser shows PHolders notifications. Always answers,
  /// within [statusWait]: a check that fails or hangs counts as unsupported.
  Future<WebPushStatus> status() => _status().timeout(statusWait,
          onTimeout: () {
        debugPrint('Browser notification status took too long.');
        return WebPushStatus.unsupported;
      }).catchError((Object e) {
        debugPrint('Could not check browser notifications: $e');
        return WebPushStatus.unsupported;
      });

  Future<WebPushStatus> _status() async {
    if (DefaultFirebaseOptions.webPushVapidKey.isEmpty) {
      return WebPushStatus.notConfigured;
    }
    if (!await _supported()) return WebPushStatus.unsupported;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    // After a reload the token is gone from memory until this browser has
    // registered again, which the session restore starts. Wait for it (or
    // start it, if nothing has), rather than calling it off in the meantime.
    if (settings.authorizationStatus == AuthorizationStatus.authorized &&
        !pushOptedOut &&
        _token == null) {
      await syncIfAllowed();
    }
    return switch (settings.authorizationStatus) {
      AuthorizationStatus.denied => WebPushStatus.blocked,
      AuthorizationStatus.authorized when !pushOptedOut && _token != null =>
        WebPushStatus.on,
      _ => WebPushStatus.off,
    };
  }

  /// Switches browser notifications on: asks the browser's permission if it
  /// has not been given, then registers this browser with the backend. Call
  /// from a tap, since browsers only ask in answer to one.
  Future<WebPushStatus> enable() async {
    if (DefaultFirebaseOptions.webPushVapidKey.isEmpty) {
      return WebPushStatus.notConfigured;
    }
    if (!await _supported()) return WebPushStatus.unsupported;
    final NotificationSettings settings;
    try {
      settings = await FirebaseMessaging.instance.requestPermission();
    } catch (e) {
      debugPrint('Could not ask for notification permission: $e');
      _registrationError = 'The browser did not answer the request to show '
          'notifications.';
      return WebPushStatus.off;
    }
    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      return settings.authorizationStatus == AuthorizationStatus.denied
          ? WebPushStatus.blocked
          : WebPushStatus.off;
    }
    pushOptedOut = false;
    await _register();
    return _token == null ? WebPushStatus.off : WebPushStatus.on;
  }

  /// Switches them off in this browser, and remembers that it was the
  /// user's choice.
  Future<void> disable() async {
    pushOptedOut = true;
    await signOut();
  }

  /// After signing in: registers this browser again if it already had
  /// permission and the user had not switched notifications off. Tokens
  /// change now and then, so this keeps the backend's copy current. Never
  /// asks for permission.
  ///
  /// Calls made while one is under way share it, so a page asking for the
  /// [status] during a reload waits for the same registration.
  Future<void> syncIfAllowed() => _syncing ??= _sync().whenComplete(() {
        _syncing = null;
      });

  Future<void>? _syncing;

  Future<void> _sync() async {
    if (DefaultFirebaseOptions.webPushVapidKey.isEmpty || pushOptedOut) return;
    if (!await _supported()) return;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    if (settings.authorizationStatus != AuthorizationStatus.authorized) return;
    await _register();
  }

  /// Before signing out, while the session still works: tells the backend
  /// to stop pushing to this browser, then drops the token so nothing more
  /// arrives here even if that call failed.
  Future<void> signOut() async {
    final token = _token;
    final role = _tokenRole ?? _role;
    _token = null;
    _tokenRole = null;
    if (token != null) {
      try {
        await _api.delete('/users/$role/push-token',
            body: {'token': token}).timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Could not unregister browser notifications: $e');
      }
    }
    await forget();
  }

  /// The session is already gone: just drop this browser's token.
  Future<void> forget() async {
    _token = null;
    if (!await _supported()) return;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken().timeout(tokenWait);
    } catch (e) {
      debugPrint('Could not delete the push token: $e');
    }
  }

  /// Gets this browser's FCM token and hands it to the backend.
  ///
  /// The token calls are deprecated in favour of register(), which yields a
  /// Firebase Installation ID instead. The backend sends with firebase-admin
  /// to FCM tokens (as it does for the patient app), so tokens it is until
  /// the backend sends to installation IDs too.
  Future<void> _register() async {
    try {
      final messaging = FirebaseMessaging.instance;
      // ignore: deprecated_member_use
      final token = await messaging
          .getToken(vapidKey: DefaultFirebaseOptions.webPushVapidKey)
          .timeout(tokenWait);
      if (token == null) return;
      final role = _role;
      await _api.post('/users/$role/push-token', body: {'token': token});
      _token = token;
      _tokenRole = role;
      _registrationError = null;
    } catch (e) {
      debugPrint('Could not register browser notifications: $e');
      _registrationError = switch (e) {
        ApiException(:final message) when message.trim().isNotEmpty => message,
        TimeoutException() =>
          'The browser took too long to set up notifications. Reload the '
              'page and try again.',
        _ => 'The browser did not give a notification token.',
      };
    }
  }
}
