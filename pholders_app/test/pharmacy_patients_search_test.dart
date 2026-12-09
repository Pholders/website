import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/data/models/claimed_prescription.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/presentation/dispensing_queue_page.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/redux/dispensing_actions.dart';
import 'package:pholders_app/features/pharmacy/orders/data/models/pharmacy_order.dart';
import 'package:pholders_app/features/pharmacy/orders/presentation/orders_page.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';
import 'package:pholders_app/features/pharmacy/patients/data/pharmacy_patient.dart';
import 'package:pholders_app/features/pharmacy/patients/presentation/pharmacy_patients_page.dart';
import 'package:pholders_app/features/pharmacy/prescriptions/presentation/pharmacy_prescriptions_page.dart';

ClaimedPrescription _script(int id, String patient,
        {String? email, String? phone, String medicine = 'Amoxicillin'}) =>
    ClaimedPrescription.fromJson({
      'prescriptionId': id,
      'prescriptionNumber': 'RX-$id',
      'patientName': patient,
      'patientEmail': email,
      'patientPhone': phone,
      'claimedAt': '2026-11-1${id % 9}T07:30:00Z',
      'medicines': [
        {'name': medicine},
      ],
    });

PharmacyOrder _order(int id, String first, String last, String status,
        {String? number, String? phone}) =>
    PharmacyOrder.fromJson({
      'id': id,
      'status': status,
      'patient_first_name': first,
      'patient_last_name': last,
      'patient_phone': phone,
      'prescription_number': number,
      'created_at': '2026-11-16T07:31:00Z',
    });

Store<AppState> _store() {
  final store = Store<AppState>(appReducer, initialState: AppState.initial());
  store.dispatch(DispensingQueueLoadedAction(awaiting: [
    _script(1, 'Naledi Khumalo', email: 'naledi@example.test'),
    _script(3, 'Thandi Mokoena', phone: '082 555 0101', medicine: 'Ibuprofen'),
  ], dispensed: [
    _script(2, 'Naledi Khumalo', email: 'naledi@example.test'),
  ]));
  store.dispatch(PharmacyOrdersLoadedAction(orders: [
    _order(20, 'Naledi', 'Khumalo', 'preparing', number: 'RX-1'),
    // No script here: an order on its own, matched by phone.
    _order(21, 'Thandi', 'Mokoena', 'ready', phone: '0825550101'),
    _order(22, 'Sipho', 'Dube', 'pending', phone: '0831112222'),
  ]));
  return store;
}

Future<void> _show(WidgetTester tester, Widget page,
    {Size size = const Size(1400, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = _store();
  // The pages load on open; the test's data is already in.
  await tester.pumpWidget(StoreProvider<AppState>(
    store: Store<AppState>(
      (state, action) => action is LoadDispensingQueueAction ||
              action is LoadPharmacyOrdersAction
          ? state
          : appReducer(state, action),
      initialState: store.state,
    ),
    child: MaterialApp(home: page),
  ));
  await tester.pump();
}

Future<void> _search(WidgetTester tester, String key, String text) async {
  await tester.enterText(
      find.descendant(
          of: find.byKey(ValueKey(key)), matching: find.byType(TextField)),
      text);
  await tester.pump();
}

void main() {
  group('who the patients are', () {
    test("a patient's scripts and orders are put together", () {
      final patients = pharmacyPatients(_store().state);
      expect(patients.map((p) => p.name),
          unorderedEquals(['Naledi Khumalo', 'Thandi Mokoena', 'Sipho Dube']));
      final naledi = patients.firstWhere((p) => p.name == 'Naledi Khumalo');
      expect(naledi.scripts, hasLength(2));
      expect(naledi.openOrders, 1);
      expect(naledi.awaiting, 1);
      expect(naledi.dispensed, 1);
      // Thandi's order has no script here, and is joined by phone.
      final thandi = patients.firstWhere((p) => p.name == 'Thandi Mokoena');
      expect(thandi.orders.single.id, 21);
      expect(thandi.openOrders, 1);
    });
  });

  group('the Patients page', () {
    testWidgets('lists them in a table, with the track on the left',
        (tester) async {
      await _show(tester, const PharmacyPatientsPage());
      expect(find.text('Naledi Khumalo'), findsOneWidget);
      expect(find.text('Sipho Dube'), findsOneWidget);
      expect(find.text('naledi@example.test'), findsOneWidget);
      expect(find.text('Total: 3'), findsOneWidget);
      for (final column in ['Patient', 'Contact', 'Prescriptions',
          'Open orders', 'Last activity', 'Latest']) {
        // Open orders is a step on the track too.
        expect(find.text(column), findsWidgets);
      }
      final track =
          tester.getRect(find.byKey(const ValueKey('patients-track')));
      expect(track.right, lessThan(tester.getRect(find.text('Sipho Dube')).left));
      String count(String id) => tester
          .widget<Text>(find.byKey(ValueKey('patients-count-$id')))
          .data!;
      expect(count('all'), '3');
      expect(count('open'), '3');
      expect(count('awaiting'), '2');
      expect(count('dispensed'), '1');
    });

    testWidgets('the search searches the group that is open', (tester) async {
      await _show(tester, const PharmacyPatientsPage());
      await _search(tester, 'patients-search', 'ibuprofen');
      expect(find.text('Thandi Mokoena'), findsOneWidget);
      expect(find.text('Naledi Khumalo'), findsNothing);

      // Dispensed has only Naledi, so the same search finds nobody there.
      await tester.tap(find.byKey(const ValueKey('patients-tab-dispensed')));
      await tester.pump();
      expect(find.byKey(const ValueKey('patients-no-match')), findsOneWidget);
      expect(find.text('No patients in Dispensed match "ibuprofen".'),
          findsOneWidget);
    });

    testWidgets('an empty group says what will appear there', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = Store<AppState>(appReducer, initialState: AppState.initial());
      store.dispatch(
          const DispensingQueueLoadedAction(awaiting: [], dispensed: []));
      store.dispatch(const PharmacyOrdersLoadedAction(orders: []));
      await tester.pumpWidget(StoreProvider<AppState>(
        store: Store<AppState>(
          (s, a) => a is LoadDispensingQueueAction ||
                  a is LoadPharmacyOrdersAction
              ? s
              : appReducer(s, a),
          initialState: store.state,
        ),
        child: const MaterialApp(home: PharmacyPatientsPage()),
      ));
      await tester.pump();
      expect(find.byKey(const ValueKey('patients-empty-all')), findsOneWidget);
      expect(find.textContaining('once they send this pharmacy'),
          findsOneWidget);
    });

    testWidgets('on a phone the search goes under the title, full width',
        (tester) async {
      await _show(tester, const PharmacyPatientsPage(),
          size: const Size(420, 900));
      final search =
          tester.getRect(find.byKey(const ValueKey('patients-search')));
      expect(search.top,
          greaterThan(tester.getRect(find.text('Patients')).bottom));
      expect(search.width, greaterThan(300));
    });
  });

  group('each page searches what it shows', () {
    testWidgets('Manage Orders, on the open step', (tester) async {
      await _show(tester, const OrdersPage());
      await _search(tester, 'orders-search', 'sipho');
      expect(find.text('Sipho Dube'), findsOneWidget);
      expect(find.text('Naledi Khumalo'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('orders-tab-ready')));
      await tester.pump();
      expect(find.byKey(const ValueKey('orders-no-match')), findsOneWidget);
    });

    testWidgets('Prescriptions, by script number', (tester) async {
      await _show(tester, const PharmacyPrescriptionsPage());
      await _search(tester, 'scripts-search', 'RX-3');
      expect(find.text('Thandi Mokoena'), findsOneWidget);
      expect(find.text('Naledi Khumalo'), findsNothing);
    });

    testWidgets('the Dispensing Queue, on the open tab', (tester) async {
      await _show(tester, const DispensingQueuePage());
      await _search(tester, 'queue-search', 'naledi');
      expect(find.text('Naledi Khumalo'), findsNWidgets(2));
      expect(find.text('Thandi Mokoena'), findsNothing);
      // The tab, not a row's status.
      await tester.tap(find.text('Awaiting').first);
      await tester.pump();
      expect(find.text('Naledi Khumalo'), findsOneWidget);
    });
  });
}
