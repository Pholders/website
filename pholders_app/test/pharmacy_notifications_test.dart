import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pholders_app/core/auth/token_storage.dart';
import 'package:pholders_app/core/di/service_locator.dart';
import 'package:pholders_app/core/network/api_client.dart';
import 'package:pholders_app/features/doctor/notifications/data/doctor_notifications_repository.dart';
import 'package:pholders_app/features/pharmacy/notifications/data/pharmacy_notifications_repository.dart';
import 'package:pholders_app/features/pharmacy/notifications/presentation/pharmacy_notifications_page.dart';
import 'package:pholders_app/shared/constants/app_constants.dart';
import 'package:pholders_app/shared/widgets/app_top_navbar.dart';

/// The pharmacy's Notifications page used to show seven made-up rows
/// ("Prescription order from Dr. Smith", a counterfeit alert), and its bell
/// always had a red dot. Both now come from /users/pharmacy/notifications.
class _NoSession extends TokenStorage {
  const _NoSession() : super(const FlutterSecureStorage());

  @override
  Future<String?> readToken() async => null;
}

/// Answers the inbox and records every request made to it.
class _Server implements HttpClientAdapter {
  _Server({this.failList = false});
  final bool failList;
  final requests = <String>[];

  static final _rows = [
    {
      'id': 1,
      'type': 'order',
      'title': 'New order to review',
      'body': 'Naledi Khumalo sent RX-48 (2 medicines) and will pay cash. '
          'Accept or decline it on Orders.',
      'created_at': DateTime.now()
          .subtract(const Duration(minutes: 5))
          .toUtc()
          .toIso8601String(),
      'is_read': false,
      'data': {'orderId': 20, 'status': 'pending'},
    },
    {
      'id': 2,
      'type': 'order',
      'title': 'Order cancelled',
      'body': 'Sipho Dube cancelled order #21 (RX-49). '
          'There is nothing more to prepare for it.',
      'created_at': DateTime.now()
          .subtract(const Duration(hours: 3))
          .toUtc()
          .toIso8601String(),
      'is_read': true,
      'data': {'orderId': 21, 'status': 'cancelled'},
    },
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // The client puts every path under /api; the tests name what follows.
    requests.add('${options.method} ${options.uri.path.replaceFirst('/api', '')}'
        '${options.data == null ? '' : ' ${jsonEncode(options.data)}'}');
    if (options.method == 'GET' && failList) {
      return ResponseBody.fromString(
        jsonEncode({'success': false, 'message': 'Error loading notifications'}),
        500,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    }
    final data = options.method == 'GET'
        ? {'notifications': _rows, 'unreadCount': 1}
        : <String, Object>{};
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

/// A list that fails in a way the server never reports: an answer the app
/// cannot read.
class _Unreadable extends PharmacyNotificationsRepository {
  _Unreadable(ApiClient client) : super(client);

  @override
  Future<List<DoctorNotification>> fetch({int limit = 100}) async =>
      throw const FormatException('not a notification');
}

void main() {
  late _Server server;
  late PharmacyNotificationsRepository repo;

  Future<void> show(WidgetTester tester,
      {bool failList = false, bool unreadable = false}) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reportError = FlutterError.onError;
    FlutterError.onError = (details) {
      // The test font draws every letter as a wide block.
      if (!details.toString().contains('overflowed')) reportError?.call(details);
    };
    addTearDown(() => FlutterError.onError = reportError);

    server = _Server(failList: failList);
    final client = ApiClient(
        tokenStorage: const _NoSession(),
        dio: Dio()..httpClientAdapter = server);
    repo = unreadable
        ? _Unreadable(client)
        : PharmacyNotificationsRepository(client);
    if (sl.isRegistered<PharmacyNotificationsRepository>()) {
      sl.unregister<PharmacyNotificationsRepository>();
    }
    sl.registerSingleton<PharmacyNotificationsRepository>(repo);
    addTearDown(() => sl.unregister<PharmacyNotificationsRepository>());

    final router = GoRouter(initialLocation: '/pharmacy/notifications', routes: [
      GoRoute(
        path: '/pharmacy/notifications',
        builder: (_, __) => const Scaffold(
          appBar: AppTopNavbar(role: AppConstants.rolePharmacy),
          body: PharmacyNotificationsPage(),
        ),
      ),
      GoRoute(
        path: '/pharmacy/prescriptions',
        builder: (_, __) => const Text('prescriptions page'),
      ),
      GoRoute(
        path: '/pharmacy/orders/:orderId',
        builder: (_, state) =>
            Text('order page ${state.pathParameters['orderId']}'),
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets("shows the pharmacy's own notifications, not sample rows",
      (tester) async {
    await show(tester);
    expect(server.requests.first, startsWith('GET /users/pharmacy/notifications'));
    expect(find.text('New order to review'), findsOneWidget);
    expect(find.text('Order cancelled'), findsOneWidget);
    expect(find.textContaining('Dr. Smith'), findsNothing);
    expect(find.textContaining('Counterfeit'), findsNothing);
    expect(find.text('1 unread'), findsOneWidget);
  });

  testWidgets('the bell counts what is unread, not a dot that is always on',
      (tester) async {
    await show(tester);
    expect(find.bySemanticsLabel('1 unread notification'), findsOneWidget);
  });

  testWidgets('opening one marks it read on the server', (tester) async {
    await show(tester);
    await tester.tap(find.text('New order to review'));
    await tester.pumpAndSettle();
    expect(server.requests,
        contains('PATCH /users/pharmacy/notifications/1/read {"read":true}'));
    expect(find.text('0 unread'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('unread notification')), findsNothing);
  });

  testWidgets('deleting one removes it on the server and says so',
      (tester) async {
    await show(tester);
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(server.requests, contains('DELETE /users/pharmacy/notifications/1'));
    expect(find.text('New order to review'), findsNothing);
    expect(find.text('Notification deleted'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('mark all read saves it and says so', (tester) async {
    await show(tester);
    await tester.tap(find.text('Mark all read'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(server.requests,
        contains('PATCH /users/pharmacy/notifications/read-all'));
    expect(find.text('All notifications marked as read'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('View order opens the order it is about', (tester) async {
    await show(tester);
    await tester.tap(find.text('View order').first);
    await tester.pumpAndSettle();
    expect(find.text('order page 20'), findsOneWidget);
  });

  testWidgets('one sent over the socket goes to the top, and on the bell',
      (tester) async {
    await show(tester);
    repo.receive(DoctorNotification.fromJson({
      'id': 9,
      'pharmacy_id': 17,
      'type': 'prescription_claim',
      'title': 'Prescription claim request',
      'body': 'Naledi Khumalo asked you to dispense RX-50.',
      'data': {'routingId': 3, 'prescriptionId': 50, 'routingOrder': 1},
      'is_read': false,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }));
    await tester.pumpAndSettle();

    expect(find.text('Prescription claim request'), findsOneWidget);
    expect(
        tester.getTopLeft(find.text('Prescription claim request')).dy,
        lessThan(tester.getTopLeft(find.text('New order to review')).dy));
    expect(find.bySemanticsLabel('2 unread notifications'), findsOneWidget);
    // Nothing was fetched again for it.
    expect(server.requests.where((r) => r.startsWith('GET')), hasLength(2));

    // Claims have a filter of their own, and open the prescriptions.
    await tester.tap(find.text('Claims'));
    await tester.pumpAndSettle();
    expect(find.text('New order to review'), findsNothing);
    await tester.tap(find.text('View prescriptions'));
    await tester.pumpAndSettle();
    expect(find.text('prescriptions page'), findsOneWidget);
  });

  testWidgets('a compliance alert is shown, with nowhere to go',
      (tester) async {
    await show(tester);
    repo.receive(DoctorNotification.fromJson({
      'id': 10,
      'type': 'compliance',
      'title': 'Compliance score updated',
      'body': 'Your compliance score is now 72.',
      'data': {'agreementId': 4, 'score': 72, 'suspended': false},
      'is_read': false,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compliance'));
    await tester.pumpAndSettle();
    expect(find.text('Compliance score updated'), findsOneWidget);
    expect(find.byIcon(Icons.verified_user_outlined), findsOneWidget);
    expect(find.text('View order'), findsNothing);
  });

  testWidgets('a failed load says so and can be tried again', (tester) async {
    await show(tester, failList: true);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('New order to review'), findsNothing);
  });

  testWidgets('an answer it cannot read stops loading and says so',
      (tester) async {
    await show(tester, unreadable: true);
    expect(find.text('Your notifications could not be loaded.'),
        findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
