import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../network/api_client.dart';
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

  Future<WebPushStatus> status() async {
    if (DefaultFirebaseOptions.webPushVapidKey.isEmpty) {
      return WebPushStatus.notConfigured;
    }
    if (!await _supported()) return WebPushStatus.unsupported;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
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
    final settings = await FirebaseMessaging.instance.requestPermission();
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
  Future<void> syncIfAllowed() async {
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
      await FirebaseMessaging.instance.deleteToken();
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
      final token = await messaging.getToken(
        vapidKey: DefaultFirebaseOptions.webPushVapidKey,
      );
      if (token == null) return;
      final role = _role;
      await _api.post('/users/$role/push-token', body: {'token': token});
      _token = token;
      _tokenRole = role;
    } catch (e) {
      debugPrint('Could not register browser notifications: $e');
    }
  }
}
