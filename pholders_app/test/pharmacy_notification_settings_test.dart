import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/core/auth/auth_actions.dart';
import 'package:pholders_app/core/auth/token_storage.dart';
import 'package:pholders_app/core/network/api_client.dart';
import 'package:pholders_app/core/notifications/web_push_service.dart';
import 'package:pholders_app/core/realtime/pharmacy_live_middleware.dart';
import 'package:pholders_app/core/realtime/realtime_gateway.dart';
import 'package:pholders_app/features/pharmacy/notifications/data/pharmacy_notifications_repository.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';
import 'package:pholders_app/features/pharmacy/settings/presentation/pharmacy_notification_settings_page.dart';

class _NoSession extends TokenStorage {
  const _NoSession() : super(const FlutterSecureStorage());

  @override
  Future<String?> readToken() async => null;
}

/// Answers /users/pharmacy/notifications/settings as the backend does: the
/// four choices, a PUT changing only those it names.
class _Server implements HttpClientAdapter {
  _Server({this.missing = false, this.refusePut = false});

  /// A server without the settings yet: 404.
  final bool missing;
  final bool refusePut;
  final requests = <String>[];
  final prefs = <String, bool>{
    'newOrders': true,
    'orderCancellations': true,
    'claimRequests': false,
    'complianceAlerts': true,
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add('${options.method} ${options.uri.path.replaceFirst('/api', '')}'
        '${options.data == null ? '' : ' ${jsonEncode(options.data)}'}');
    ResponseBody reply(int status, Map<String, Object?> body) =>
        ResponseBody.fromString(jsonEncode(body), status,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    if (missing) return reply(404, {'success': false, 'message': 'Not found'});
    if (options.method == 'PUT') {
      if (refusePut) {
        return reply(500, {'success': false, 'message': 'Could not save'});
      }
      prefs.addAll(Map<String, bool>.from(options.data as Map));
    }
    return reply(200, {
      'success': true,
      'data': {'notificationPreferences': prefs},
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Settings that fail in a way the server never reports.
class _Unreadable extends PharmacyNotificationsRepository {
  _Unreadable(ApiClient client) : super(client);

  @override
  Future<Map<String, bool>> fetchSettings() async =>
      throw const FormatException('not settings');
}

/// This browser's notifications as the settings page sees them.
class _Push extends WebPushService {
  _Push(this.answer, {this.error})
      : super(ApiClient(tokenStorage: const _NoSession()));
  final WebPushStatus answer;
  final String? error;

  @override
  Future<WebPushStatus> status() async => answer;

  @override
  String? get registrationError => error;
}

/// Records what the live feed asks of the socket.
class _Gateway extends RealtimeGateway {
  _Gateway() : super(wsUrl: 'ws://test');
  String? token;
  RealtimeOrderEventCallback? onOrderEvent;
  void Function(Map<String, dynamic>)? onNotification;
  int disconnects = 0;

  @override
  void connect(
    String token, {
    RealtimeOrderEventCallback? onOrderEvent,
    void Function(Map<String, dynamic> notification)? onNotification,
    void Function()? onReconnect,
  }) {
    this.token = token;
    this.onOrderEvent = onOrderEvent;
    this.onNotification = onNotification;
  }

  @override
  void disconnect() => disconnects++;
}

void main() {
  group('Notification Settings', () {
    late _Server server;

    Future<void> show(WidgetTester tester, _Server s,
        {WebPushService? push}) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final reportError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (!details.toString().contains('overflowed')) {
          reportError?.call(details);
        }
      };
      addTearDown(() => FlutterError.onError = reportError);
      server = s;
      final repo = PharmacyNotificationsRepository(ApiClient(
          tokenStorage: const _NoSession(),
          dio: Dio()..httpClientAdapter = server));
      await tester.pumpWidget(MaterialApp(
          home: PharmacyNotificationSettingsPage(
              repository: repo, push: push)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    bool on(WidgetTester tester, String key) => tester
        .widget<Switch>(find.descendant(
            of: find.byKey(ValueKey('notify-$key')),
            matching: find.byType(Switch)))
        .value;

    testWidgets("shows the pharmacy's four choices as the server has them",
        (tester) async {
      await show(tester, _Server());
      expect(server.requests.first,
          'GET /users/pharmacy/notifications/settings');
      expect(on(tester, 'newOrders'), isTrue);
      expect(on(tester, 'orderCancellations'), isTrue);
      expect(on(tester, 'claimRequests'), isFalse);
      expect(on(tester, 'complianceAlerts'), isTrue);
      // None of the mock's controls, which saved nothing.
      expect(find.text('Quiet Hours'), findsNothing);
      expect(find.text('Sound alerts'), findsNothing);
      expect(find.text('Save Changes'), findsNothing);
    });

    testWidgets('a choice is saved as it is made, and only that one',
        (tester) async {
      await show(tester, _Server());
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('notify-newOrders')),
          matching: find.byType(Switch)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(server.requests,
          contains('PUT /users/pharmacy/notifications/settings '
              '{"newOrders":false}'));
      expect(on(tester, 'newOrders'), isFalse);
      expect(find.text('New orders notifications are off'), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('a refused save is put back and says so', (tester) async {
      await show(tester, _Server(refusePut: true));
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('notify-claimRequests')),
          matching: find.byType(Switch)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(on(tester, 'claimRequests'), isFalse);
      expect(find.text('Could not save that'), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('settings it cannot read stop loading and offer a retry',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          home: PharmacyNotificationSettingsPage(
              repository: _Unreadable(ApiClient(
                  tokenStorage: const _NoSession(),
                  dio: Dio()..httpClientAdapter = _Server())))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('notification-settings-error')),
          findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a server without the settings says so plainly',
        (tester) async {
      await show(tester, _Server(missing: true));
      expect(find.textContaining('not available on this server yet'),
          findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(find.byKey(const ValueKey('notify-newOrders')), findsNothing);
    });

    bool browserOn(WidgetTester tester) => tester
        .widget<Switch>(find.descendant(
            of: find.byKey(const ValueKey('browser-notifications')),
            matching: find.byType(Switch)))
        .value;

    testWidgets('after a reload, browser notifications still read as on',
        (tester) async {
      // The status waits for this browser to register again, so the page
      // shows what the browser has, not the gap while it re-registers.
      await show(tester, _Server(), push: _Push(WebPushStatus.on));
      await tester.pumpAndSettle();
      expect(browserOn(tester), isTrue);
    });

    testWidgets("a server that refuses this browser says why", (tester) async {
      await show(tester, _Server(),
          push: _Push(WebPushStatus.off,
              error: 'No pharmacy profile for this account'));
      await tester.pumpAndSettle();
      expect(browserOn(tester), isFalse);
      expect(
          find.text('This browser could not be registered for notifications: '
              'No pharmacy profile for this account'),
          findsOneWidget);
    });
  });

  group('the live feed', () {
    late _Gateway gateway;
    late PharmacyNotificationsRepository repo;
    late List<Object> seen;
    late Store<AppState> store;

    setUp(() {
      gateway = _Gateway();
      repo = PharmacyNotificationsRepository(ApiClient(
          tokenStorage: const _NoSession(),
          dio: Dio()..httpClientAdapter = _Server()));
      seen = [];
      store = Store<AppState>(appReducer,
          initialState: AppState.initial(),
          middleware: [
            (store, action, next) {
              seen.add(action);
              next(action);
            },
            ...createPharmacyLiveMiddleware(
                gateway: gateway, notifications: repo),
          ]);
    });

    test('opens when a pharmacy signs in, with its token', () {
      store.dispatch(const LoginSuccessAction(
          token: 'jwt', role: 'pharmacy', userName: 'Bryanston Central'));
      expect(gateway.token, 'jwt');
    });

    test('a doctor gets no pharmacy feed', () {
      store.dispatch(const LoginSuccessAction(
          token: 'jwt', role: 'doctor', userName: 'Dr Dube'));
      expect(gateway.token, isNull);
    });

    test('notification:new reaches the bell and the inbox', () async {
      store.dispatch(const RestoreSessionAction(
          token: 'jwt', role: 'pharmacy', userName: 'Bryanston Central'));
      final arrived = repo.arrived.first;
      gateway.onNotification!({
        'id': 12,
        'type': 'order',
        'title': 'New order to review',
        'body': '…',
        'data': {'orderId': 20},
        'is_read': false,
        'created_at': '2026-12-09T08:00:00Z',
      });
      expect(repo.unread.value, 1);
      expect((await arrived).id, 12);
    });

    test('an order event reloads the orders', () {
      store.dispatch(const LoginSuccessAction(
          token: 'jwt', role: 'pharmacy', userName: 'Bryanston Central'));
      seen.clear();
      gateway.onOrderEvent!('order:incoming', {'order': {'id': 20}});
      expect(seen.whereType<LoadPharmacyOrdersAction>(), hasLength(1));
    });

    test('closes when the session ends', () {
      store.dispatch(const LoginSuccessAction(
          token: 'jwt', role: 'pharmacy', userName: 'Bryanston Central'));
      final before = gateway.disconnects;
      store.dispatch(const SessionExpiredAction());
      expect(gateway.disconnects, greaterThan(before));
    });
  });
}
