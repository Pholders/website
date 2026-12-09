import '../../dispensing_queue/data/models/claimed_prescription.dart';
import '../../orders/data/models/pharmacy_order.dart';

/// The window the Insights page looks at.
enum InsightsPeriod {
  week('This week'),
  month('This month'),
  year('This year');

  const InsightsPeriod(this.label);
  final String label;

  /// Where the window starts: Monday, the 1st, or 1 January.
  DateTime start(DateTime now) => switch (this) {
        InsightsPeriod.week =>
          DateTime(now.year, now.month, now.day - (now.weekday - 1)),
        InsightsPeriod.month => DateTime(now.year, now.month),
        InsightsPeriod.year => DateTime(now.year),
      };
}

/// One bar of the sales trend.
class TrendBucket {
  const TrendBucket(this.label, this.from, this.until, this.revenue);

  /// "Mon", "16", "Nov".
  final String label;
  final DateTime from;
  final DateTime until;
  final double revenue;
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// What the Insights page shows for one period, worked out from the
/// pharmacy's own orders and dispensed scripts. The backend has no reports
/// endpoint, so nothing here is fetched separately.
///
/// Revenue is what collected orders came to (patient and scheme together),
/// counted when the order was collected; a collected order is a paid one, as
/// on Billing & Payments.
class Insights {
  factory Insights({
    required List<PharmacyOrder> orders,
    required List<ClaimedPrescription> dispensed,
    required InsightsPeriod period,
    required DateTime now,
  }) {
    final start = period.start(now);
    bool inPeriod(DateTime? at) =>
        at != null && !at.toLocal().isBefore(start) && !at.toLocal().isAfter(now);
    DateTime? collectedAt(PharmacyOrder o) => o.updatedAt ?? o.createdAt;

    final collected = orders
        .where((o) =>
            o.status == OrderStatus.pickedUp && inPeriod(collectedAt(o)))
        .toList()
      ..sort((a, b) => collectedAt(b)!.compareTo(collectedAt(a)!));
    final revenue =
        collected.fold<double>(0, (sum, o) => sum + (o.totalAmount ?? 0));
    final placed = orders.where((o) => inPeriod(o.createdAt)).length;

    // Medicines handed over in the period, most often first.
    final counts = <String, int>{};
    final names = <String, String>{};
    for (final script in dispensed) {
      if (!inPeriod(script.dispensedAt ?? script.claimedAt)) continue;
      for (final m in script.medicines) {
        final name = m.name.trim();
        if (name.isEmpty) continue;
        final key = name.toLowerCase();
        names.putIfAbsent(key, () => name);
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    final top = counts.entries.toList()
      ..sort((a, b) => b.value != a.value
          ? b.value.compareTo(a.value)
          : names[a.key]!.compareTo(names[b.key]!));

    // The trend's bars: days of the week, days of the month, or months.
    final buckets = <TrendBucket>[];
    void add(String label, DateTime from, DateTime until) {
      final sum = collected
          .where((o) {
            final at = collectedAt(o)!.toLocal();
            return !at.isBefore(from) && at.isBefore(until);
          })
          .fold<double>(0, (s, o) => s + (o.totalAmount ?? 0));
      buckets.add(TrendBucket(label, from, until, sum));
    }

    switch (period) {
      case InsightsPeriod.week:
        for (var i = 0; i < 7; i++) {
          final day = DateTime(start.year, start.month, start.day + i);
          add(_days[i], day, DateTime(day.year, day.month, day.day + 1));
        }
      case InsightsPeriod.month:
        final days = DateTime(start.year, start.month + 1, 0).day;
        for (var d = 1; d <= days; d++) {
          add('$d', DateTime(start.year, start.month, d),
              DateTime(start.year, start.month, d + 1));
        }
      case InsightsPeriod.year:
        for (var m = 1; m <= 12; m++) {
          add(_months[m - 1], DateTime(start.year, m),
              DateTime(start.year, m + 1));
        }
    }

    return Insights._(
      period: period,
      revenue: revenue,
      ordersPlaced: placed,
      collected: collected,
      topMedicines: [
        for (final e in top.take(5)) (names[e.key]!, e.value),
      ],
      trend: buckets,
    );
  }

  Insights._({
    required this.period,
    required this.revenue,
    required this.ordersPlaced,
    required this.collected,
    required this.topMedicines,
    required this.trend,
  });

  final InsightsPeriod period;

  /// What collected orders came to.
  final double revenue;

  /// Orders patients placed in the period, whatever became of them.
  final int ordersPlaced;

  /// Collected orders, newest first.
  final List<PharmacyOrder> collected;

  /// Up to five medicines and how many times each was dispensed.
  final List<(String, int)> topMedicines;

  final List<TrendBucket> trend;

  /// Revenue per collected order, or null with none.
  double? get averageOrder =>
      collected.isEmpty ? null : revenue / collected.length;
}
