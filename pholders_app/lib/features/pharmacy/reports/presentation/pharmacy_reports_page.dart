import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/stats_bar.dart';
import '../../billing/data/order_money.dart';
import '../../dispensing_queue/data/models/claimed_prescription.dart';
import '../../dispensing_queue/redux/dispensing_actions.dart';
import '../../inventory/data/inventory_item.dart';
import '../../inventory/data/inventory_repository.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/redux/orders_actions.dart';
import '../data/insights.dart';

const Color _teal = Color(0xFF309CA3);
const Color _aqua = Color(0xFF6DD0D8);
const Color _textDark = Color(0xFF1F2937);
const Color _textMuted = Color(0xFF6B7280);
const Color _faint = Color(0xFF9CA3AF);
const Color _rule = Color(0xFFF3F4F6);

/// From this width the cards sit two to a row.
const double _twoUpWidth = 900;

/// Insights: how the pharmacy is doing over a week, a month or a year, from
/// its own orders, dispensed scripts and stock.
///
/// It used to be invented throughout: R 45,320.50 of revenue, 1,240 orders,
/// trend percentages, nine sample medicines and made-up transactions. Every
/// figure now comes from what the pharmacy has done (see [Insights]), and
/// the stock from its inventory.
class PharmacyReportsPage extends StatefulWidget {
  const PharmacyReportsPage({super.key, this.inventory, this.now});

  final InventoryRepository? inventory;

  /// Today, for tests.
  final DateTime? now;

  @override
  State<PharmacyReportsPage> createState() => _PharmacyReportsPageState();
}

class _PharmacyReportsPageState extends State<PharmacyReportsPage> {
  InsightsPeriod _period = InsightsPeriod.month;

  late final InventoryRepository? _inventory = widget.inventory ??
      (sl.isRegistered<InventoryRepository>() ? sl<InventoryRepository>() : null);

  InventorySummary? _stock;
  List<InventoryItem> _lowStock = const [];
  bool _stockLoading = true;
  String? _stockError;

  @override
  void initState() {
    super.initState();
    _loadStock();
  }

  Future<void> _loadStock() async {
    final repo = _inventory;
    if (repo == null) {
      setState(() {
        _stockLoading = false;
        _stockError = 'Stock is not available here.';
      });
      return;
    }
    setState(() {
      _stockLoading = true;
      _stockError = null;
    });
    try {
      final results = await Future.wait([
        repo.fetchSummary(),
        repo.fetchItems(lowStock: true, limit: 5),
      ]);
      if (!mounted) return;
      setState(() {
        _stock = results[0] as InventorySummary;
        _lowStock = (results[1] as InventoryPageResult).items;
        _stockLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _stockLoading = false;
        _stockError = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, _ViewModel>(
      converter: _ViewModel.fromStore,
      onInit: (store) {
        store.dispatch(const LoadPharmacyOrdersAction());
        store.dispatch(const LoadDispensingQueueAction());
      },
      builder: (context, vm) {
        final insights = Insights(
          orders: vm.orders,
          dispensed: vm.dispensed,
          period: _period,
          now: widget.now ?? DateTime.now(),
        );
        return Scaffold(
          backgroundColor: const Color(0xFFE8F8F8),
          body: LayoutBuilder(builder: (context, constraints) {
            final twoUp = constraints.maxWidth >= _twoUpWidth;
            Widget pair(Widget a, Widget b, {int aFlex = 1}) => twoUp
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: aFlex, child: a),
                        const SizedBox(width: 16),
                        Expanded(child: b),
                      ],
                    ),
                  )
                : Column(children: [a, const SizedBox(height: 16), b]);
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(vm, compact: !twoUp),
                  const SizedBox(height: 16),
                  _buildTotals(vm, insights),
                  const SizedBox(height: 16),
                  pair(_buildTrend(vm, insights), _buildTopMedicines(vm, insights),
                      aFlex: 2),
                  const SizedBox(height: 16),
                  pair(_buildStock(), _buildRecent(vm, insights)),
                ],
              ),
            );
          }),
        );
      },
    );
  }

  // ─── Header ───────────────────────────────────────────────────────────────

  Widget _buildHeader(_ViewModel vm, {required bool compact}) {
    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Insights',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: _textDark,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'How the pharmacy is doing, from its orders, scripts and stock',
          style: TextStyle(fontSize: 14, color: _textMuted),
        ),
      ],
    );
    final periods = Wrap(
      spacing: 4,
      children: [
        for (final p in InsightsPeriod.values)
          InkWell(
            key: ValueKey('insights-period-${p.name}'),
            onTap: () => setState(() => _period = p),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: p == _period ? Colors.black : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                p.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: p == _period ? Colors.white : _textMuted,
                ),
              ),
            ),
          ),
      ],
    );
    final refresh = IconButton(
      tooltip: 'Refresh',
      onPressed: vm.loading
          ? null
          : () {
              vm.onRefresh();
              _loadStock();
            },
      icon: const Icon(Icons.refresh, color: _textMuted),
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [const Expanded(child: title), refresh]),
          const SizedBox(height: 12),
          periods,
        ],
      );
    }
    return Row(
      children: [const Expanded(child: title), periods, const SizedBox(width: 8), refresh],
    );
  }

  // ─── Totals ───────────────────────────────────────────────────────────────

  Widget _buildTotals(_ViewModel vm, Insights insights) {
    String show(String value) => vm.ordersLoaded ? value : '–';
    final average = insights.averageOrder;
    final top = insights.topMedicines;
    return StatsBar(
      key: const ValueKey('insights-totals'),
      keyPrefix: 'insights',
      items: [
        StatItem(
          label: 'Total Revenue',
          value: show(rands(insights.revenue)),
          subtitle: 'From collected orders',
          icon: StatsBar.icon(Icons.payments_outlined),
        ),
        StatItem(
          label: 'Total Orders',
          value: show('${insights.ordersPlaced}'),
          subtitle: 'Placed ${insights.period.label.toLowerCase()}',
          icon: StatsBar.asset('assets/orders-icon.png'),
        ),
        StatItem(
          label: 'Avg Order Value',
          value: show(average == null ? 'None yet' : rands(average)),
          subtitle: 'Per collected order',
          icon: StatsBar.icon(Icons.calculate_outlined),
        ),
        StatItem(
          label: 'Top Medication',
          value: vm.scriptsLoaded
              ? (top.isEmpty ? 'None yet' : top.first.$1)
              : '–',
          subtitle: top.isEmpty
              ? 'Most dispensed'
              : 'Dispensed ${top.first.$2} time${top.first.$2 == 1 ? '' : 's'}',
          icon: StatsBar.asset('assets/pill-icon.png'),
        ),
      ],
    );
  }

  // ─── Cards ────────────────────────────────────────────────────────────────

  /// A white card on the teal edge, with a heading and an optional link.
  Widget _card({
    required Key key,
    required String title,
    String? subtitle,
    (String, String)? link,
    required Widget child,
  }) {
    return ClipRRect(
      key: key,
      borderRadius: BorderRadius.circular(25),
      child: Container(
        color: Colors.white,
        // The edge is painted under the content rather than stretched in a
        // Row, so the card can sit in a scroll view of unbounded height.
        child: Stack(
          children: [
            Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 11, color: _aqua)),
            Padding(
              padding: const EdgeInsets.only(left: 11),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: _textDark)),
                              if (subtitle != null)
                                Text(subtitle,
                                    style: const TextStyle(
                                        fontSize: 12, color: _textMuted)),
                            ],
                          ),
                        ),
                        if (link != null)
                          TextButton(
                            onPressed: () => context.go(link.$2),
                            child: Text(link.$1,
                                style: const TextStyle(
                                    fontSize: 12, color: _teal)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    child,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A small grey line saying what will appear in an empty card, and how.
  Widget _note(String text, {Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: _faint)),
        ),
      );

  Widget _loading() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: LogoLoader(size: 48)),
      );

  // ─── Sales trend ──────────────────────────────────────────────────────────

  Widget _buildTrend(_ViewModel vm, Insights insights) {
    final buckets = insights.trend;
    final peak = buckets.fold<double>(0, (m, b) => b.revenue > m ? b.revenue : m);
    final Widget body;
    if (!vm.ordersLoaded) {
      body = _loading();
    } else if (peak == 0) {
      body = _note(
        'No sales ${insights.period.label.toLowerCase()} yet. Each order a '
        'patient collects adds its total here, on the day it was collected.',
        key: const ValueKey('insights-trend-empty'),
      );
    } else {
      // Only some labels under the bars, so they never run together.
      final every = buckets.length > 12 ? 5 : 1;
      body = SizedBox(
        height: 180,
        child: Column(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in buckets)
                    Expanded(
                      child: Tooltip(
                        message: '${_bucketName(b, insights.period)}: '
                            '${rands(b.revenue)}',
                        child: Semantics(
                          label: '${_bucketName(b, insights.period)}, '
                              '${rands(b.revenue)}',
                          child: Padding(
                            // The 2px gap between bars.
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: b.revenue == 0
                                    ? 0.0
                                    : (b.revenue / peak).clamp(0.02, 1.0),
                                child: Container(
                                  constraints:
                                      const BoxConstraints(maxWidth: 28),
                                  decoration: const BoxDecoration(
                                    color: _teal,
                                    borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(4)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(height: 1, color: const Color(0xFFE5E7EB)),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final (i, b) in buckets.indexed)
                  Expanded(
                    child: Text(
                      i % every == 0 ? b.label : '',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: const TextStyle(fontSize: 10, color: _textMuted),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    return _card(
      key: const ValueKey('insights-trend'),
      title: 'Sales',
      subtitle: '${insights.period.label}: ${rands(insights.revenue)} '
          'from ${insights.collected.length} collected '
          'order${insights.collected.length == 1 ? '' : 's'}',
      child: body,
    );
  }

  static String _bucketName(TrendBucket b, InsightsPeriod period) =>
      switch (period) {
        InsightsPeriod.week => b.label,
        InsightsPeriod.month => 'Day ${b.label}',
        InsightsPeriod.year => b.label,
      };

  // ─── Top medicines ────────────────────────────────────────────────────────

  Widget _buildTopMedicines(_ViewModel vm, Insights insights) {
    final top = insights.topMedicines;
    final Widget body;
    if (!vm.scriptsLoaded) {
      body = _loading();
    } else if (top.isEmpty) {
      body = _note(
        'Nothing dispensed ${insights.period.label.toLowerCase()} yet. The '
        'medicines on each script you dispense are counted here.',
        key: const ValueKey('insights-top-empty'),
      );
    } else {
      final most = top.first.$2;
      body = Column(
        children: [
          for (final (name, count) in top)
            Padding(
              key: ValueKey('insights-top-$name'),
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: _textDark)),
                      ),
                      Text('$count',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _textDark)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // A share of the width, not a measured one: the card sits
                  // in an IntrinsicHeight, which cannot measure a builder.
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: count / most,
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: _teal,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return _card(
      key: const ValueKey('insights-top'),
      title: 'Top medicines',
      subtitle: 'Times dispensed, ${insights.period.label.toLowerCase()}',
      child: body,
    );
  }

  // ─── Stock ────────────────────────────────────────────────────────────────

  Widget _buildStock() {
    final stock = _stock;
    final Widget body;
    if (_stockLoading) {
      body = _loading();
    } else if (stock == null) {
      body = Column(
        children: [
          _note(_stockError ?? 'Stock could not be loaded.'),
          if (_inventory != null)
            TextButton(onPressed: _loadStock, child: const Text('Try again')),
        ],
      );
    } else if (stock.totalActive == 0) {
      body = _note(
        'No stock yet. Add the medicines you keep on Inventory, and how '
        'much of each is on hand shows here.',
        key: const ValueKey('insights-stock-empty'),
      );
    } else {
      Widget figure(String label, int value, Color dot) => Expanded(
            child: Column(
              key: ValueKey('insights-stock-$label'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration:
                        BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(label,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(fontSize: 11, color: _textMuted)),
                  ),
                ]),
                const SizedBox(height: 2),
                Text('$value',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _textDark)),
              ],
            ),
          );
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            figure('In stock list', stock.totalActive, _teal),
            figure('Low', stock.lowStock, const Color(0xFFF59E0B)),
            figure('Out', stock.outOfStock, const Color(0xFFDC2626)),
            figure('Expiring', stock.expiringSoon, const Color(0xFFF59E0B)),
          ]),
          const SizedBox(height: 14),
          const Text('Running low',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _textDark)),
          const SizedBox(height: 6),
          if (_lowStock.isEmpty)
            const Text('Nothing is at or below its reorder level.',
                style: TextStyle(fontSize: 12, color: _faint))
          else
            for (final item in _lowStock)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(item.medicationName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(fontSize: 12, color: _textDark)),
                    ),
                    Text(
                      item.quantityOnHand == 0
                          ? 'None left'
                          : '${item.quantityOnHand} left · reorder at '
                              '${item.lowStockThreshold}',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
        ],
      );
    }
    return _card(
      key: const ValueKey('insights-stock'),
      title: 'Stock',
      subtitle: 'As it stands now',
      link: ('Inventory', AppRoutes.pharmacyInventory),
      child: body,
    );
  }

  // ─── Recent sales ─────────────────────────────────────────────────────────

  Widget _buildRecent(_ViewModel vm, Insights insights) {
    final recent = insights.collected.take(5).toList();
    final Widget body;
    if (!vm.ordersLoaded) {
      body = _loading();
    } else if (recent.isEmpty) {
      body = _note(
        'No orders collected ${insights.period.label.toLowerCase()} yet. '
        'Each one appears here once the patient pays and collects it.',
        key: const ValueKey('insights-recent-empty'),
      );
    } else {
      body = Column(
        children: [
          for (final o in recent)
            InkWell(
              key: ValueKey('insights-sale-${o.id}'),
              onTap: () => context.go(AppRoutes.pharmacyOrderDetail
                  .replaceFirst(':orderId', '${o.id}')),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: _rule)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(o.patientName ?? 'Unknown patient',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _textDark)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(o.paymentLabel,
                          style: const TextStyle(
                              fontSize: 12, color: _textMuted)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(_when(o.updatedAt ?? o.createdAt),
                          style: const TextStyle(
                              fontSize: 12, color: _textMuted)),
                    ),
                    Text(rands(o.totalAmount ?? 0),
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _textDark)),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    return _card(
      key: const ValueKey('insights-recent'),
      title: 'Recent sales',
      subtitle: 'Collected orders, newest first',
      link: ('Billing', AppRoutes.pharmacyBilling),
      child: body,
    );
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// "16 Nov".
  static String _when(DateTime? at) {
    if (at == null) return 'Date unknown';
    final l = at.toLocal();
    return '${l.day} ${_months[l.month - 1]}';
  }
}

class _ViewModel {
  _ViewModel({
    required this.orders,
    required this.dispensed,
    required this.ordersLoaded,
    required this.scriptsLoaded,
    required this.loading,
    required this.onRefresh,
  });

  factory _ViewModel.fromStore(Store<AppState> store) {
    final orders = store.state.pharmacyOrdersState;
    final scripts = store.state.dispensingState;
    return _ViewModel(
      orders: orders.orders,
      dispensed: scripts.dispensed,
      ordersLoaded: orders.hasLoadedOnce,
      scriptsLoaded: scripts.hasLoadedOnce,
      loading: orders.isLoading || scripts.isLoading,
      onRefresh: () {
        store.dispatch(const LoadPharmacyOrdersAction());
        store.dispatch(const LoadDispensingQueueAction());
      },
    );
  }

  final List<PharmacyOrder> orders;
  final List<ClaimedPrescription> dispensed;
  final bool ordersLoaded;
  final bool scriptsLoaded;
  final bool loading;
  final VoidCallback onRefresh;
}
