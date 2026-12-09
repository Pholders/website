import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/features/pharmacy/billing/data/order_money.dart';
import 'package:pholders_app/features/pharmacy/billing/presentation/pharmacy_billing_page.dart';
import 'package:pholders_app/features/pharmacy/orders/data/models/pharmacy_order.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';

/// The shape `GET /orders/pharmacy/queue` returns.
PharmacyOrder _order(int id, String status,
        {String payment = 'cash',
        String? total,
        String? share,
        String first = 'Naledi',
        String last = 'Khumalo',
        String? reason}) =>
    PharmacyOrder.fromJson({
      'id': id,
      'status': status,
      'payment_type': payment,
      'total_amount': total,
      'patient_responsibility': share,
      'patient_first_name': first,
      'patient_last_name': last,
      'prescription_number': 'RX-$id',
      'rejection_reason': reason,
      'created_at': '2026-11-16T07:31:00Z',
    });

final _orders = [
  _order(1, 'pending'),
  _order(2, 'accepted', payment: 'medical_aid', total: '800.00'),
  _order(3, 'preparing',
      payment: 'medical_aid', total: '1000.00', share: '150.00',
      first: 'Sipho', last: 'Dube'),
  _order(4, 'ready', total: '250.00', first: 'Thandi', last: 'Mokoena'),
  _order(5, 'picked_up', total: '1250.00', first: 'Lerato', last: 'Nkosi'),
  _order(6, 'picked_up',
      payment: 'medical_aid', total: '600.00', share: '100.00'),
  _order(7, 'claim_rejected',
      payment: 'medical_aid', total: '400.00', share: '0.00',
      reason: 'Not covered'),
  _order(8, 'cancelled', total: '90.00'),
];

void main() {
  group('who pays what', () {
    test('each order is at the right payment step', () {
      expect(_orders.map((o) => o.paymentStage), [
        PaymentStage.notQuoted,
        PaymentStage.claimToRecord,
        PaymentStage.awaitingPayment,
        PaymentStage.awaitingPayment,
        PaymentStage.paid,
        PaymentStage.paid,
        PaymentStage.claimRejected,
        PaymentStage.cancelled,
      ]);
    });

    test('a scheme pays the total less the patient\'s share', () {
      final sipho = _orders[2];
      expect(sipho.schemePays, 850);
      expect(sipho.patientPays, 150);
      // Cash: the patient pays it all.
      expect(_orders[3].schemePays, 0);
      expect(_orders[3].patientPays, 250);
      // A rejected claim leaves the patient owing the whole total.
      expect(_orders[6].schemePays, 0);
      expect(_orders[6].patientPays, 400);
    });

    test('the totals', () {
      final t = BillingTotals(_orders);
      expect(t.collected, 1250 + 100);
      expect(t.awaiting, 150 + 250 + 400);
      expect(t.schemes, 850 + 500);
      expect(t.claimsToRecord, 1);
      expect(rands(1350), 'R1 350.00');
    });
  });

  group('the page', () {
    Future<void> show(WidgetTester tester, List<PharmacyOrder> orders,
        {Size size = const Size(1400, 900)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final seeded =
          Store<AppState>(appReducer, initialState: AppState.initial());
      seeded.dispatch(PharmacyOrdersLoadedAction(orders: orders));
      await tester.pumpWidget(StoreProvider<AppState>(
        // The page asks for the orders on open; the test's are already in.
        store: Store<AppState>(
          (s, a) => a is LoadPharmacyOrdersAction ? s : appReducer(s, a),
          initialState: seeded.state,
        ),
        child: const MaterialApp(home: PharmacyBillingPage()),
      ));
      await tester.pump();
    }

    String value(WidgetTester tester, String label) => tester
        .widget<Text>(find.byKey(ValueKey('billing-value-$label')))
        .data!;

    testWidgets('shows the totals as the dashboard does, with icons',
        (tester) async {
      await show(tester, _orders);
      expect(find.text('BillingPage'), findsNothing);
      expect(value(tester, 'Collected'), 'R1 350.00');
      expect(value(tester, 'Awaiting Payment'), 'R800.00');
      expect(value(tester, 'Medical Aid'), 'R1 350.00');
      expect(value(tester, 'Claims to Record'), '1');
      final card = find.byKey(const ValueKey('billing-totals'));
      expect(find.descendant(of: card, matching: find.byType(Icon)),
          findsNWidgets(4));
    });

    testWidgets('the track counts each step, beside the table',
        (tester) async {
      await show(tester, _orders);
      String count(String id) =>
          tester.widget<Text>(find.byKey(ValueKey('billing-count-$id'))).data!;
      expect(count('all'), '8');
      expect(count('notQuoted'), '1');
      expect(count('claimToRecord'), '1');
      expect(count('awaitingPayment'), '2');
      expect(count('paid'), '2');
      expect(count('claimRejected'), '1');
      expect(count('cancelled'), '1');
      final track = tester.getRect(find.byKey(const ValueKey('billing-track')));
      final row = tester.getRect(find.byKey(const ValueKey('billing-row-1')));
      expect(track.right, lessThan(row.left));
    });

    testWidgets('each step has the columns it needs', (tester) async {
      await show(tester, _orders);
      await tester.tap(find.byKey(const ValueKey('billing-tab-awaitingPayment')));
      await tester.pump();
      expect(find.text('Scheme pays'), findsOneWidget);
      expect(find.text('R850.00'), findsOneWidget);
      expect(find.text('R150.00'), findsOneWidget);
      expect(find.text('Cash order'), findsOneWidget);
      expect(find.text('Lerato Nkosi'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('billing-tab-claimRejected')));
      await tester.pump();
      expect(find.text('Patient owes'), findsOneWidget);
      expect(find.text('R400.00'), findsOneWidget);
      expect(find.text('Not covered'), findsOneWidget);
    });

    testWidgets('the search searches the step that is open', (tester) async {
      await show(tester, _orders);
      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('billing-search')),
              matching: find.byType(TextField)),
          'sipho');
      await tester.pump();
      expect(find.text('Sipho Dube'), findsOneWidget);
      expect(find.text('Thandi Mokoena'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('billing-tab-paid')));
      await tester.pump();
      expect(find.byKey(const ValueKey('billing-no-match')), findsOneWidget);
    });

    testWidgets('an empty step says what will appear there', (tester) async {
      await show(tester, const []);
      expect(find.byKey(const ValueKey('billing-empty-all')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('billing-tab-claimToRecord')));
      await tester.pump();
      expect(find.textContaining('record what the scheme paid'),
          findsOneWidget);
    });

    testWidgets('on a phone the track runs across the top', (tester) async {
      await show(tester, _orders, size: const Size(420, 1000));
      final track = tester.getRect(find.byKey(const ValueKey('billing-track')));
      final row = tester.getRect(find.byKey(const ValueKey('billing-row-1')));
      expect(track.bottom, lessThan(row.top));
    });
  });
}
