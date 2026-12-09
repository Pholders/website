import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/core/auth/auth_actions.dart';
import 'package:pholders_app/core/di/service_locator.dart';
import 'package:pholders_app/core/realtime/realtime_gateway.dart';
import 'package:pholders_app/core/routing/app_routes.dart';
import 'package:pholders_app/features/pharmacy/orders/data/models/pharmacy_order.dart';
import 'package:pholders_app/features/pharmacy/orders/presentation/orders_page.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';

class _NoSocket extends RealtimeGateway {
  @override
  void connect(String token,
      {RealtimeOrderEventCallback? onOrderEvent,
      void Function(Map<String, dynamic> notification)? onNotification,
      void Function()? onReconnect}) {}

  @override
  void disconnect() {}
}

/// Serves one order, and the statuses it may move to.
class _Server implements HttpClientAdapter {
  _Server(this.order);
  final Map<String, Object?> order;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final Object body = options.uri.path.endsWith('meta/statuses')
        ? {
            'success': true,
            'data': {
              'statuses': ['pending', 'accepted', 'preparing', 'ready'],
              'allowedTransitions': {
                'pending': ['accepted', 'rejected'],
              },
            },
          }
        : {
            'success': true,
            'data': {'order': order, 'history': <Object>[]},
          };
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Shows Manage Orders as the app does: the list and one order share a
/// page, so opening an order updates it in place.
Future<void> _show(WidgetTester tester, Map<String, Object?> order,
    {String at = '/pharmacy/orders/7'}) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  sl.allowReassignment = true;
  sl.registerSingleton<Dio>(
      Dio(BaseOptions(baseUrl: 'https://test.example/api/'))
        ..httpClientAdapter = _Server(order));
  sl.registerSingleton<RealtimeGateway>(_NoSocket());

  final store = Store<AppState>(appReducer, initialState: AppState.initial());
  store.dispatch(const LoginSuccessAction(
      token: 't', role: 'pharmacy', userName: 'Bryanston Central'));
  store.dispatch(
      PharmacyOrdersLoadedAction(orders: [PharmacyOrder.fromJson(order)]));
  Page<void> page(String? id) => NoTransitionPage(
      key: const ValueKey('pharmacy-orders'),
      child: OrdersPage(openOrderId: id));
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: AppRoutes.pharmacyOrders,
        pageBuilder: (_, __) => page(null),
      ),
      GoRoute(
        path: AppRoutes.pharmacyOrderDetail,
        pageBuilder: (_, state) => page(state.pathParameters['orderId']),
      ),
    ],
  );
  await tester.pumpWidget(StoreProvider<AppState>(
    store: store,
    child: MaterialApp.router(routerConfig: router),
  ));
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Finder _inTrack(Finder finder) => find.descendant(
    of: find.byKey(const ValueKey('order-track')), matching: finder);

void main() {
  testWidgets('a new pickup order shows only what it has', (tester) async {
    await _show(tester, {
      'id': 7,
      'reference': 'ORD-0007',
      'status': 'pending',
      'payment_type': 'self',
      'fulfillment_type': 'pickup',
      'patient_first_name': 'Naledi',
      'patient_last_name': 'Khumalo',
    });

    // Named for the patient; the order number is not shown.
    expect(tester.widget<Text>(find.byKey(const ValueKey('order-title'))).data,
        'Naledi Khumalo');
    expect(find.textContaining('ORD-0007'), findsNothing);
    expect(find.text('Order No.'), findsNothing);
    // Its steps are on the track, in place of the list's.
    expect(find.byKey(const ValueKey('order-track')), findsOneWidget);
    expect(find.byKey(const ValueKey('orders-track')), findsNothing);
    expect(find.text('Order progress'), findsOneWidget);
    // Self-pay: no claim steps.
    expect(_inTrack(find.text('Awaiting claim')), findsNothing);
    expect(find.text('Collection'), findsOneWidget);
    expect(find.text('Delivery'), findsNothing);
    // Nothing to show, so no empty sections.
    expect(find.text('Items'), findsNothing);
    expect(find.text('Total'), findsNothing);
    expect(find.text('Linked Prescription'), findsNothing);
    expect(find.text('Status History'), findsNothing);
    expect(find.text('Not provided'), findsNothing);
    // What can be done next.
    expect(find.text('Order Actions'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
  });

  testWidgets('a medical-aid delivery shows its claim steps and address',
      (tester) async {
    await _show(tester, {
      'id': 7,
      'status': 'awaiting_claim',
      'payment_type': 'medical_aid',
      'fulfillment_type': 'delivery',
      'delivery_address': '12 Main Road, Bryanston',
      'total_amount': '250.00',
    });

    expect(_inTrack(find.text('Awaiting claim')), findsOneWidget);
    expect(_inTrack(find.text('Claim approved')), findsOneWidget);
    // New and Accepted are behind it, ticked.
    expect(_inTrack(find.byIcon(Icons.check)), findsNWidgets(2));
    expect(find.text('Delivery'), findsWidgets);
    expect(find.text('12 Main Road, Bryanston'), findsOneWidget);
    expect(find.text('250.00'), findsOneWidget);
    expect(find.text('Order Actions'), findsNothing);
  });

  testWidgets('only the details scroll; the heading and track stay',
      (tester) async {
    await _show(tester, {
      'id': 7,
      'reference': 'ORD-0007',
      'status': 'pending',
      'payment_type': 'self',
      'fulfillment_type': 'pickup',
      'patient_first_name': 'Naledi',
      'patient_last_name': 'Khumalo',
      'patient_phone': '0821234567',
      'total_amount': '250.00',
    });
    tester.view.physicalSize = const Size(1400, 700);
    await tester.pump();

    final title = find.byKey(const ValueKey('order-title'));
    final track = find.byKey(const ValueKey('order-track'));
    final titleTop = tester.getTopLeft(title).dy;
    final trackTop = tester.getTopLeft(track).dy;
    final meta = find.textContaining('Placed on:');
    final metaTop = tester.getTopLeft(meta).dy;

    await tester.drag(find.byKey(const ValueKey('order-details-scroll')),
        const Offset(0, -300));
    await tester.pump();

    expect(tester.getTopLeft(title).dy, titleTop);
    // The page's heading is the way back, the name and share, print and
    // call, in one row above the track; no "Manage Orders >" trail.
    final back = find.byIcon(Icons.arrow_back);
    expect(tester.getCenter(back).dy, closeTo(tester.getCenter(title).dy, 2));
    expect(tester.getCenter(find.byTooltip('Share')).dy,
        closeTo(tester.getCenter(title).dy, 2));
    expect(find.byTooltip('Print'), findsOneWidget);
    expect(find.byTooltip('Call'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.text('Manage Orders'), findsNothing);
    expect(find.textContaining('>'), findsNothing);
    expect(tester.getBottomLeft(title).dy, lessThan(trackTop));
    // The name is said once, in the heading.
    expect(find.text('Naledi Khumalo'), findsNWidgets(2));
    // Once in the heading, once among the patient's details.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('order-details-scroll')),
            matching: find.text('Naledi Khumalo')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('order-details-scroll')),
            matching: back),
        findsNothing);
    expect(tester.getTopLeft(track).dy, trackTop);
    expect(tester.getTopLeft(meta).dy, lessThan(metaTop));
  });

  testWidgets('a declined order ends its track on Declined, and says why',
      (tester) async {
    await _show(tester, {
      'id': 7,
      'status': 'rejected',
      'rejection_reason': 'Out of stock',
    });

    expect(_inTrack(find.text('Declined')), findsOneWidget);
    expect(find.text('This order was declined. Reason: Out of stock'),
        findsOneWidget);
  });

  testWidgets('opening an order and going back stays on the one page',
      (tester) async {
    await _show(tester, {'id': 7, 'status': 'pending'},
        at: '/pharmacy/orders');
    // The list, on the New step.
    await tester.tap(find.byKey(const ValueKey('orders-tab-new')));
    await tester.pump();
    final page = tester.state(find.byType(OrdersPage));

    await tester.tap(find.byKey(const ValueKey('order-row-7')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('order-track')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-title')), findsOneWidget);
    // The same page, updated in place: not a new one.
    expect(tester.state(find.byType(OrdersPage)), same(page));

    await tester.tap(find.byIcon(Icons.arrow_back));
    await _settle(tester);
    expect(find.byKey(const ValueKey('orders-track')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-row-7')), findsOneWidget);
    // Still on the step it was on.
    expect(find.byKey(const ValueKey('orders-empty-new')), findsNothing);
    expect(tester.state(find.byType(OrdersPage)), same(page));
  });
}
