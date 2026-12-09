import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/data/models/claimed_prescription.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/redux/dispensing_actions.dart';
import 'package:pholders_app/features/pharmacy/inventory/data/inventory_item.dart';
import 'package:pholders_app/features/pharmacy/inventory/data/inventory_repository.dart';
import 'package:pholders_app/features/pharmacy/orders/data/models/pharmacy_order.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_actions.dart';
import 'package:pholders_app/features/pharmacy/reports/data/insights.dart';
import 'package:pholders_app/features/pharmacy/reports/presentation/pharmacy_reports_page.dart';
import 'package:pholders_app/shared/theme/app_theme.dart';
import 'package:pholders_app/shared/widgets/stats_bar.dart';

/// Wednesday 18 November 2026, midday.
final _now = DateTime(2026, 11, 18, 12);

PharmacyOrder _order(int id, String status, String total, DateTime at,
        {String first = 'Naledi', String payment = 'cash'}) =>
    PharmacyOrder.fromJson({
      'id': id,
      'status': status,
      'payment_type': payment,
      'total_amount': total,
      'patient_first_name': first,
      'patient_last_name': 'Khumalo',
      'created_at': at.subtract(const Duration(hours: 2)).toIso8601String(),
      'updated_at': at.toIso8601String(),
    });

ClaimedPrescription _dispensed(int id, DateTime at, List<String> medicines) =>
    ClaimedPrescription.fromJson({
      'prescriptionId': id,
      'prescriptionNumber': 'RX-$id',
      'patientName': 'Naledi Khumalo',
      'dispensedAt': at.toIso8601String(),
      'medicines': [
        for (final m in medicines) {'name': m},
      ],
    });

final _orders = [
  // This week (Monday 16th on).
  _order(1, 'picked_up', '300.00', DateTime(2026, 11, 16, 10)),
  _order(2, 'picked_up', '150.00', DateTime(2026, 11, 18, 9),
      first: 'Sipho', payment: 'medical_aid'),
  // Earlier this month.
  _order(3, 'picked_up', '550.00', DateTime(2026, 11, 3, 9), first: 'Thandi'),
  // Placed this week, not collected: an order, not revenue.
  _order(4, 'ready', '999.00', DateTime(2026, 11, 17, 9)),
  // Last month.
  _order(5, 'picked_up', '1000.00', DateTime(2026, 10, 20, 9)),
];

final _scripts = [
  _dispensed(1, DateTime(2026, 11, 16, 10), ['Amoxicillin', 'Paracetamol']),
  _dispensed(2, DateTime(2026, 11, 17, 10), ['Amoxicillin']),
  _dispensed(3, DateTime(2026, 10, 2, 10), ['Ibuprofen', 'Ibuprofen']),
];

class _Stock implements InventoryRepository {
  _Stock({this.empty = false});
  final bool empty;

  @override
  Future<InventorySummary> fetchSummary() async => empty
      ? const InventorySummary(
          totalActive: 0, lowStock: 0, outOfStock: 0, expiringSoon: 0, expired: 0)
      : const InventorySummary(
          totalActive: 12, lowStock: 2, outOfStock: 1, expiringSoon: 3, expired: 0);

  @override
  Future<InventoryPageResult> fetchItems({
    InventoryFilter filter = InventoryFilter.all,
    String? search,
    bool lowStock = false,
    int? expiringWithinDays,
    bool includeInactive = false,
    int limit = 50,
    int offset = 0,
  }) async {
    final items = empty
        ? <InventoryItem>[]
        : [
            InventoryItem.fromJson({
              'id': 1,
              'medication_name': 'Metformin 500mg',
              'quantity_on_hand': 4,
              'low_stock_threshold': 20,
            }),
          ];
    return InventoryPageResult(
        items: items, total: items.length, limit: limit, offset: offset);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _show(WidgetTester tester,
    {List<PharmacyOrder>? orders,
    List<ClaimedPrescription>? scripts,
    bool emptyStock = false,
    double width = 1400}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seeded = Store<AppState>(appReducer, initialState: AppState.initial());
  seeded.dispatch(PharmacyOrdersLoadedAction(orders: orders ?? _orders));
  seeded.dispatch(DispensingQueueLoadedAction(
      awaiting: const [], dispensed: scripts ?? _scripts));
  await tester.pumpWidget(StoreProvider<AppState>(
    // The page asks for its data on open; the test's is already in.
    store: Store<AppState>(
      (s, a) => a is LoadPharmacyOrdersAction || a is LoadDispensingQueueAction
          ? s
          : appReducer(s, a),
      initialState: seeded.state,
    ),
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: PharmacyReportsPage(
          inventory: _Stock(empty: emptyStock), now: _now),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

String _value(WidgetTester tester, String label) => tester
    .widget<Text>(find.byKey(ValueKey('insights-value-$label')))
    .data!;

void main() {
  group('the figures', () {
    test('this month: collected revenue, orders placed, top medicine', () {
      final i = Insights(
          orders: _orders,
          dispensed: _scripts,
          period: InsightsPeriod.month,
          now: _now);
      expect(i.revenue, 300 + 150 + 550);
      expect(i.ordersPlaced, 4);
      expect(i.collected.map((o) => o.id), [2, 1, 3]);
      expect(i.averageOrder, closeTo(1000 / 3, 0.01));
      expect(i.topMedicines.first, ('Amoxicillin', 2));
      expect(i.trend, hasLength(30));
      expect(i.trend[15].revenue, 300); // the 16th
    });

    test('this week starts on Monday', () {
      final i = Insights(
          orders: _orders,
          dispensed: _scripts,
          period: InsightsPeriod.week,
          now: _now);
      expect(i.revenue, 450);
      expect(i.trend.map((b) => b.label),
          ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']);
      expect(i.trend.first.revenue, 300);
      expect(i.trend[2].revenue, 150);
    });

    test('this year counts last month too', () {
      final i = Insights(
          orders: _orders,
          dispensed: _scripts,
          period: InsightsPeriod.year,
          now: _now);
      expect(i.revenue, 2000);
      expect(i.topMedicines.first, ('Amoxicillin', 2));
      expect(i.topMedicines, contains(('Ibuprofen', 2)));
      expect(i.trend[9].revenue, 1000); // October
    });
  });

  group('the page', () {
    testWidgets('the totals are real, in the dashboard card', (tester) async {
      await _show(tester);
      expect(tester.widget(find.byKey(const ValueKey('insights-totals'))),
          isA<StatsBar>());
      expect(_value(tester, 'Total Revenue'), 'R1 000.00');
      expect(_value(tester, 'Total Orders'), '4');
      expect(_value(tester, 'Avg Order Value'), 'R333.33');
      expect(_value(tester, 'Top Medication'), 'Amoxicillin');
      // None of the sample figures it used to show.
      expect(find.textContaining('45,320'), findsNothing);
      expect(find.text('Paracetamol 500mg'), findsNothing);
      expect(find.text('vs previous period'), findsNothing);
    });

    testWidgets('the period changes every figure', (tester) async {
      await _show(tester);
      await tester.tap(find.byKey(const ValueKey('insights-period-week')));
      await tester.pump();
      expect(_value(tester, 'Total Revenue'), 'R450.00');
      expect(find.text('Mon'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('insights-period-year')));
      await tester.pump();
      expect(_value(tester, 'Total Revenue'), 'R2 000.00');
    });

    testWidgets('sales, top medicines, stock and recent sales are shown',
        (tester) async {
      await _show(tester);
      expect(find.byTooltip('Day 16: R300.00'), findsOneWidget);
      expect(find.byKey(const ValueKey('insights-top-Amoxicillin')),
          findsOneWidget);
      expect(find.text('Metformin 500mg'), findsOneWidget);
      expect(find.text('4 left · reorder at 20'), findsOneWidget);
      expect(find.byKey(const ValueKey('insights-sale-2')), findsOneWidget);
      // Not collected, so not a sale.
      expect(find.byKey(const ValueKey('insights-sale-4')), findsNothing);
    });

    testWidgets('with nothing yet, each card says what will appear there',
        (tester) async {
      await _show(tester,
          orders: const [], scripts: const [], emptyStock: true);
      expect(_value(tester, 'Total Revenue'), 'R0.00');
      expect(_value(tester, 'Avg Order Value'), 'None yet');
      expect(_value(tester, 'Top Medication'), 'None yet');
      for (final key in [
        'insights-trend-empty',
        'insights-top-empty',
        'insights-stock-empty',
        'insights-recent-empty',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
    });

    testWidgets('it lays out on a phone', (tester) async {
      await _show(tester, width: 380);
      expect(find.byKey(const ValueKey('insights-totals')), findsOneWidget);
      final trend = tester.getRect(find.byKey(const ValueKey('insights-trend')));
      final top = tester.getRect(find.byKey(const ValueKey('insights-top')));
      expect(top.top, greaterThan(trend.bottom));
    });
  });
}
