import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/features/pharmacy/orders/data/models/pharmacy_order.dart';
import 'package:pholders_app/features/pharmacy/orders/presentation/orders_page.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';

PharmacyOrder _order(int id, String status,
        {String payment = 'self',
        String fulfilment = 'pickup',
        Object? total,
        String? reason,
        String? script}) =>
    PharmacyOrder.fromJson({
      'id': id,
      'status': status,
      'payment_type': payment,
      'fulfillment_type': fulfilment,
      'total_amount': total,
      'rejection_reason': reason,
      'patient_first_name': 'Patient',
      'patient_last_name': '$id',
      'prescription_number': script,
      'created_at': '2026-11-16T10:00:00Z',
    });

void main() {
  late Store<AppState> store;

  Future<void> show(WidgetTester tester, List<PharmacyOrder> orders,
      {Size size = const Size(1400, 1000)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = Store<AppState>(appReducer, initialState: AppState.initial());
    await tester.pumpWidget(StoreProvider<AppState>(
      store: store,
      child: const MaterialApp(home: OrdersPage()),
    ));
    store.dispatch(PharmacyOrdersLoadedAction(orders: orders));
    await tester.pump();
  }

  String count(WidgetTester tester, String step) => tester
      .widget<Text>(find.byKey(ValueKey('orders-count-$step')))
      .data!;

  testWidgets('the track sits on the left and counts each step',
      (tester) async {
    await show(tester, [
      _order(1, 'pending'),
      _order(2, 'pending'),
      _order(3, 'ready', total: 120),
      _order(4, 'rejected', reason: 'Out of stock'),
      _order(5, 'cancelled'),
    ]);
    final track = tester.getRect(find.byKey(const ValueKey('orders-track')));
    final row = tester.getRect(find.byKey(const ValueKey('order-row-1')));
    expect(track.right, lessThan(row.left));
    expect(count(tester, 'all'), '5');
    expect(count(tester, 'new'), '2');
    expect(count(tester, 'ready'), '1');
    expect(count(tester, 'cancelled'), '2');
    expect(count(tester, 'preparing'), '0');
  });

  testWidgets('a step opens its orders, with the columns it needs',
      (tester) async {
    await show(tester, [
      _order(1, 'pending', payment: 'medical_aid', script: 'RX-1'),
      _order(3, 'ready', total: 120, fulfilment: 'delivery'),
      _order(4, 'rejected', reason: 'Out of stock'),
    ]);

    await tester.tap(find.byKey(const ValueKey('orders-tab-new')));
    await tester.pump();
    expect(find.byKey(const ValueKey('order-row-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-row-3')), findsNothing);
    expect(find.text('Payment'), findsOneWidget);
    expect(find.text('Medical aid'), findsOneWidget);
    expect(find.text('Status'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('orders-tab-ready')));
    await tester.pump();
    expect(find.byKey(const ValueKey('order-row-3')), findsOneWidget);
    expect(find.text('Getting it'), findsOneWidget);
    expect(find.text('Delivery'), findsOneWidget);
    expect(find.text('R120.00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('orders-tab-cancelled')));
    await tester.pump();
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('Out of stock'), findsOneWidget);
    expect(find.text('Action'), findsNothing);
  });

  testWidgets('no cell is left blank or null', (tester) async {
    await show(tester, [_order(1, 'pending')]);
    expect(find.text('No script number'), findsOneWidget);
    expect(find.text('—'), findsNothing);
    expect(find.textContaining('null'), findsNothing);

  });

  testWidgets('a finished order says so in its action, not a dash',
      (tester) async {
    await show(tester, [
      _order(1, 'picked_up', total: 80),
      _order(2, 'rejected', reason: 'Out of stock'),
    ]);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Declined'), findsOneWidget);
    expect(find.text('—'), findsNothing);
  });

  testWidgets('an empty step says what will appear there and how',
      (tester) async {
    await show(tester, [_order(1, 'pending')]);
    await tester.tap(find.byKey(const ValueKey('orders-tab-preparing')));
    await tester.pump();
    expect(find.text('Nothing being prepared.'), findsOneWidget);
    expect(find.textContaining('until you mark them ready'), findsOneWidget);
  });

  testWidgets('on a narrow screen the track runs across the top',
      (tester) async {
    await show(tester, [_order(1, 'pending')], size: const Size(600, 900));
    final track = tester.getRect(find.byKey(const ValueKey('orders-track')));
    final row = tester.getRect(find.byKey(const ValueKey('order-row-1')));
    expect(track.bottom, lessThan(row.top));
  });
}
