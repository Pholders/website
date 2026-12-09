import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/core/network/api_exception.dart';
import 'package:pholders_app/features/pharmacy/orders/data/models/pharmacy_order.dart';
import 'package:pholders_app/features/pharmacy/orders/presentation/orders_page.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';

/// Order changes on the pharmacy's Orders list say how they went (SRS BR-040,
/// raised again after the 2026-12-07 demo). A failure used to show only when
/// the list was empty, so with orders on screen it went unnoticed, and a
/// success was never confirmed.
PharmacyOrder _order(int id, String status) => PharmacyOrder.fromJson({
      'id': id,
      'status': status,
      'payment_type': 'self',
      'fulfillment_type': 'pickup',
      'total_amount': '250.00',
      'patient_first_name': 'Naledi',
      'patient_last_name': 'Khumalo',
      'prescription_number': 'RX-$id',
      'created_at': '2026-11-16T07:31:00Z',
    });

void main() {
  late Store<AppState> store;
  late List<Object> seen;

  Future<void> show(WidgetTester tester, List<PharmacyOrder> orders) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    seen = [];
    store = Store<AppState>(
      (state, action) {
        seen.add(action);
        return appReducer(state, action);
      },
      initialState: AppState.initial(),
    );
    await tester.pumpWidget(StoreProvider<AppState>(
      store: store,
      child: const MaterialApp(home: OrdersPage()),
    ));
    store.dispatch(PharmacyOrdersLoadedAction(orders: orders));
    await tester.pump();
  }

  Future<void> settleToast(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('accepting an order confirms it', (tester) async {
    await show(tester, [_order(20, 'pending'), _order(21, 'pending')]);
    await tester.tap(find.text('Accept').first);
    await tester.pumpAndSettle();
    await tester.enterText(
        // The dialog's box, not the page's search.
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)), '250');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Accept'));
    await tester.pumpAndSettle();

    final sent = seen.whereType<AcceptOrderAction>().single;
    expect(sent.orderId, 20);
    sent.result!.complete();
    await settleToast(tester);
    expect(find.text('Order #20 accepted. The patient is told the total.'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('a refused change says why, even with orders on screen',
      (tester) async {
    await show(tester, [_order(20, 'accepted'), _order(21, 'pending')]);
    await tester.tap(find.text('Start preparing'));
    await tester.pump();

    final sent = seen.whereType<SetOrderStatusAction>().single;
    sent.result!.completeError(const ApiException(
      message: 'This order can no longer be changed',
      statusCode: 409,
      kind: ApiErrorKind.http,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Order #20 not updated'), findsOneWidget);
    expect(find.text('This order can no longer be changed'), findsOneWidget);
    expect(find.textContaining('marked as'), findsNothing);
  });

  testWidgets('declining confirms the patient is told', (tester) async {
    await show(tester, [_order(20, 'pending')]);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    await tester.enterText(
        // The dialog's box, not the page's search.
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Out of stock');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Decline'));
    await tester.pumpAndSettle();

    final sent = seen.whereType<RejectOrderAction>().single;
    expect(sent.reason, 'Out of stock');
    sent.result!.complete();
    await settleToast(tester);
    expect(find.text('Order #20 declined. The patient is told why.'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('an empty tab says what will appear there and how',
      (tester) async {
    await show(tester, const []);
    expect(find.text('No orders yet.'), findsOneWidget);
    expect(find.textContaining('When a patient sends a script'), findsOneWidget);

    await tester.tap(find.text('Ready'));
    await tester.pump();
    expect(find.text('Nothing ready.'), findsOneWidget);
    expect(find.textContaining('until the patient collects them'),
        findsOneWidget);
  });
}
