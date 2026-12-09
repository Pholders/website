import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/features/doctor/prescriptions/data/models/prescription.dart'
    as api;
import 'package:pholders_app/features/doctor/prescriptions/presentation/prescriptions_screen.dart';
import 'package:pholders_app/features/doctor/prescriptions/redux/prescriptions_state.dart';

/// The shape `GET /prescriptions` returns for the doctor.
api.Prescription _rx(int id, String patient, String status,
        {bool dispensed = false, String? revokeReason}) =>
    api.Prescription.fromJson({
      'id': id,
      'prescriptionNumber': 'RX-$id',
      'patient': patient,
      'patientId': id,
      'diagnosis': 'Diagnosis $id',
      'status': status,
      'createdAt': '2026-10-29T08:00:00Z',
      'isDispensed': dispensed,
      if (dispensed) 'dispensedByPharmacyName': 'Bryanston Central',
      if (dispensed) 'dispensedAt': '2026-11-02T08:00:00Z',
      'revokeReason': revokeReason,
    });

Future<void> _show(WidgetTester tester, List<api.Prescription> rows,
    {Size size = const Size(1400, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final base = AppState.initial();
  final store = Store<AppState>(
    (s, _) => s,
    initialState: AppState(
      authState: base.authState,
      appointmentsState: base.appointmentsState,
      prescriptionsState:
          PrescriptionsState(prescriptions: rows, hasLoadedOnce: true),
      reviewsState: base.reviewsState,
      dispensingState: base.dispensingState,
      pharmacyOrdersState: base.pharmacyOrdersState,
    ),
  );
  await tester.pumpWidget(StoreProvider<AppState>(
    store: store,
    child: const MaterialApp(home: Scaffold(body: PrescriptionsScreen())),
  ));
  await tester.pumpAndSettle();
}

final _rows = [
  _rx(1, 'Naledi Khumalo', 'pending'),
  _rx(2, 'Sipho Dube', 'signed'),
  _rx(3, 'Thandi Mokoena', 'signed', dispensed: true),
  _rx(4, 'Lerato Nkosi', 'revoked', revokeReason: 'Wrong dose'),
];

Finder _in(String key, Finder finder) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: finder);

void main() {
  testWidgets('the track sits on the left with counts, in place of the chips',
      (tester) async {
    await _show(tester, _rows);

    final track = tester.getRect(find.byKey(const ValueKey('rxs-track')));
    final row = tester.getRect(find.text('Naledi Khumalo'));
    expect(track.right, lessThan(row.left));
    String count(String step) =>
        tester.widget<Text>(find.byKey(ValueKey('rxs-count-$step'))).data!;
    expect(count('all'), '4');
    expect(count('pending'), '1');
    expect(count('approved'), '1');
    expect(count('dispensed'), '1');
    expect(count('expired'), '0');
    expect(count('revoked'), '1');
  });

  testWidgets('a step opens its prescriptions, with the columns it needs',
      (tester) async {
    await _show(tester, _rows);
    expect(find.text('Status'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rxs-tab-dispensed')));
    await tester.pump();
    expect(find.text('Thandi Mokoena'), findsOneWidget);
    expect(find.text('Naledi Khumalo'), findsNothing);
    expect(find.text('Status'), findsNothing);
    expect(find.text('Dispensed by Bryanston Central on 02 Nov'),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rxs-tab-revoked')));
    await tester.pump();
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('Wrong dose'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rxs-tab-pending')));
    await tester.pump();
    expect(find.text('Naledi Khumalo'), findsOneWidget);
    expect(find.text('Status'), findsNothing);
    expect(find.text('Reason'), findsNothing);
  });

  testWidgets('an empty step says what will appear there, and how',
      (tester) async {
    await _show(tester, _rows);
    await tester.tap(find.byKey(const ValueKey('rxs-tab-expired')));
    await tester.pump();
    expect(find.byKey(const ValueKey('rxs-empty-expired')), findsOneWidget);
    expect(find.textContaining('ran out before a pharmacy dispensed them'),
        findsOneWidget);
  });

  testWidgets("opening one shows its own progress; back returns to the step",
      (tester) async {
    await _show(tester, _rows);
    await tester.tap(find.byKey(const ValueKey('rxs-tab-approved')));
    await tester.pump();
    await tester.tap(find.text('Sipho Dube'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rxs-track')), findsNothing);
    expect(find.byKey(const ValueKey('rx-track')), findsOneWidget);
    expect(find.text('Prescription progress'), findsOneWidget);
    // Signed, so Pending is behind it, ticked.
    expect(_in('rx-track', find.byIcon(Icons.check)), findsOneWidget);
    expect(_in('rx-track', find.text('Dispensed')), findsOneWidget);
    // The track sits left of the details, under the heading.
    final track = tester.getRect(find.byKey(const ValueKey('rx-track')));
    final ref = tester.getRect(find.text('RX-2'));
    expect(track.right, lessThan(ref.left));
    expect(tester.getBottomLeft(find.byKey(const ValueKey('rx-title'))).dy,
        lessThan(track.top));

    await tester.tap(find.byKey(const ValueKey('detail-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rxs-track')), findsOneWidget);
    expect(find.text('Sipho Dube'), findsOneWidget);
    expect(find.text('Naledi Khumalo'), findsNothing);
  });

  testWidgets('a revoked one ends its track on Revoked', (tester) async {
    await _show(tester, _rows);
    await tester.tap(find.text('Lerato Nkosi'));
    await tester.pumpAndSettle();
    expect(_in('rx-track', find.text('Revoked')), findsOneWidget);
    expect(_in('rx-track', find.byIcon(Icons.check)), findsNWidgets(2));
  });

  testWidgets('on a narrow screen the track runs across the top',
      (tester) async {
    await _show(tester, _rows, size: const Size(700, 900));
    final track = tester.getRect(find.byKey(const ValueKey('rxs-track')));
    final row = tester.getRect(find.text('Naledi Khumalo'));
    expect(track.bottom, lessThan(row.top));
  });
}
