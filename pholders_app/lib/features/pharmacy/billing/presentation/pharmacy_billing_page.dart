import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/page_search_field.dart';
import '../../../../shared/widgets/progress_track.dart';
import '../../../../shared/widgets/stats_bar.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/redux/orders_actions.dart';
import '../data/order_money.dart';

const Color _aqua = Color(0xFF6DD0D8);
const Color _textDark = Color(0xFF1F2937);
const Color _textMuted = Color(0xFF6B7280);
const Color _cell = Color(0xFF4B5563);

/// Below this width the track runs across the top instead of down the left.
const double _sideTrackWidth = 760;

Color _stageColour(PaymentStage? stage) => switch (stage) {
      null => ProgressTrack.allColour,
      PaymentStage.notQuoted => const Color(0xFFFBBF24),
      PaymentStage.claimToRecord => const Color(0xFF3B82F6),
      PaymentStage.claimRejected => const Color(0xFFDC2626),
      PaymentStage.awaitingPayment => const Color(0xFFF97316),
      PaymentStage.paid => const Color(0xFF34D399),
      PaymentStage.cancelled => const Color(0xFF9CA3AF),
    };

/// What an empty step says, and in a lighter line what will appear there.
const _emptyNotes = <PaymentStage?, (String, String)>{
  null: (
    'No orders to bill yet.',
    'Each order a patient places appears here, with what it costs and who '
        'pays.',
  ),
  PaymentStage.notQuoted: (
    'Nothing waiting for a price.',
    'New orders wait here until you accept them with a total.',
  ),
  PaymentStage.claimToRecord: (
    'No claims to record.',
    'Medical aid orders wait here until you record what the scheme paid.',
  ),
  PaymentStage.claimRejected: (
    'No rejected claims.',
    'When a scheme turns a claim down the order comes here, and the patient '
        'owes the whole total.',
  ),
  PaymentStage.awaitingPayment: (
    'Nobody owes anything right now.',
    'Priced orders wait here until the patient pays and collects.',
  ),
  PaymentStage.paid: (
    'Nothing paid yet.',
    'Orders appear here once the patient has paid and collected.',
  ),
  PaymentStage.cancelled: (
    'Nothing cancelled.',
    'Cancelled and declined orders appear here; nothing is owed on them.',
  ),
};

/// A column: its heading, its share of the width, and its cell.
class _Col {
  const _Col(this.title, this.flex, this.cell);
  final String title;
  final int flex;
  final String Function(PharmacyOrder) cell;
}

/// Billing & Payments: what each order costs, who pays it (the patient at
/// the counter, or their medical aid scheme), and whether it has been paid.
/// Built from the orders, which carry all of it; the backend has no
/// separate billing record for a pharmacy. A row opens its order.
///
/// It was a placeholder that showed its own class name.
class PharmacyBillingPage extends StatefulWidget {
  const PharmacyBillingPage({super.key});

  @override
  State<PharmacyBillingPage> createState() => _PharmacyBillingPageState();
}

class _PharmacyBillingPageState extends State<PharmacyBillingPage> {
  /// Null for All.
  PaymentStage? _stage;
  String _query = '';

  static const _steps = <PaymentStage?>[
    null,
    PaymentStage.notQuoted,
    PaymentStage.claimToRecord,
    PaymentStage.awaitingPayment,
    PaymentStage.paid,
    PaymentStage.claimRejected,
    PaymentStage.cancelled,
  ];

  bool _matches(PharmacyOrder o) => matchesSearch(_query, [
        o.patientName,
        o.prescriptionNumber,
        '#${o.id}',
        o.paymentLabel,
      ]);

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, _ViewModel>(
      converter: _ViewModel.fromStore,
      onInit: (store) => store.dispatch(const LoadPharmacyOrdersAction()),
      builder: (context, vm) => Scaffold(
        backgroundColor: const Color(0xFFE8F8F8),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(builder: (context, constraints) {
            final side = constraints.maxWidth >= _sideTrackWidth;
            final table = _buildTable(vm);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(vm),
                const SizedBox(height: 16),
                _buildTotals(vm),
                const SizedBox(height: 16),
                if (side)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 210, child: _buildTrack(vm)),
                        const SizedBox(width: 16),
                        Expanded(child: table),
                      ],
                    ),
                  )
                else ...[
                  _buildTrack(vm, across: true),
                  const SizedBox(height: 4),
                  Expanded(child: table),
                ],
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _buildHeader(_ViewModel vm) {
    final narrow = MediaQuery.sizeOf(context).width < 900;
    final search = PageSearchField(
      key: const ValueKey('billing-search'),
      hint: 'Search patient, script or order number',
      width: narrow ? null : 280,
      onChanged: (q) => setState(() => _query = q),
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Billing & Payments',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'What each order costs, who pays it, and whether it is paid',
                style: TextStyle(fontSize: 14, color: _textMuted),
              ),
            ],
          ),
        ),
        if (!narrow) ...[search, const SizedBox(width: 8)],
        IconButton(
          tooltip: 'Refresh',
          onPressed: vm.loading ? null : vm.onRefresh,
          icon: const Icon(Icons.refresh, color: _textMuted),
        ),
      ],
    );
    if (!narrow) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, const SizedBox(height: 12), search],
    );
  }

  /// The totals, as the dashboard lays out its: one card on the teal edge,
  /// an icon over each.
  Widget _buildTotals(_ViewModel vm) {
    final t = BillingTotals(vm.orders);
    String money(double amount) => vm.loaded ? rands(amount) : '–';
    return StatsBar(
      key: const ValueKey('billing-totals'),
      keyPrefix: 'billing',
      items: [
        StatItem(
            label: 'Collected',
            value: money(t.collected),
            subtitle: 'Paid by patients',
            icon: StatsBar.icon(Icons.payments_outlined)),
        StatItem(
            label: 'Awaiting Payment',
            value: money(t.awaiting),
            subtitle: 'Due when collected',
            icon: StatsBar.icon(Icons.schedule)),
        StatItem(
            label: 'Medical Aid',
            value: money(t.schemes),
            subtitle: 'Covered by schemes',
            icon: StatsBar.icon(Icons.health_and_safety_outlined)),
        StatItem(
            label: 'Claims to Record',
            value: vm.loaded ? '${t.claimsToRecord}' : '–',
            subtitle: 'Waiting on a scheme',
            icon: StatsBar.icon(Icons.receipt_long_outlined)),
      ],
    );
  }

  Widget _buildTrack(_ViewModel vm, {bool across = false}) {
    return ProgressTrack(
      keyPrefix: 'billing',
      across: across,
      selected: _stage?.name ?? 'all',
      onSelect: (id) => setState(() => _stage =
          id == 'all' ? null : PaymentStage.values.byName(id)),
      steps: [
        for (final step in _steps)
          TrackStep(
            id: step?.name ?? 'all',
            label: step?.label ?? 'All',
            colour: _stageColour(step),
            // A rejected claim and a cancelled order are not steps on the
            // way to being paid.
            apart: step == PaymentStage.claimRejected ||
                step == PaymentStage.cancelled,
            count: !vm.loaded
                ? null
                : vm.orders
                    .where((o) => step == null || o.paymentStage == step)
                    .length,
          ),
      ],
    );
  }

  /// The columns each step needs.
  List<_Col> _columnsFor(PaymentStage? stage) {
    final patient = _Col('Patient', 3, (o) => o.patientName ?? 'Unknown patient');
    final order = _Col('Order', 2,
        (o) => o.prescriptionNumber == null
            ? o.reference
            : '${o.reference} · ${o.prescriptionNumber}');
    final payment = _Col('Payment', 2, (o) => o.paymentLabel);
    final total = _Col('Total', 2, (o) => o.totalLabel == '—'
        ? 'Not quoted yet'
        : o.totalLabel);
    final scheme = _Col('Scheme pays', 2,
        (o) => o.isMedicalAid ? rands(o.schemePays) : 'Cash order');
    final patientPays =
        _Col('Patient pays', 2, (o) => rands(o.patientPays));
    final placed = _Col('Placed', 2, (o) => _when(o.createdAt));
    return switch (stage) {
      null => [
          patient,
          order,
          payment,
          total,
          patientPays,
          _Col('Status', 2, (o) => o.paymentStage.label),
        ],
      PaymentStage.notQuoted => [patient, order, payment, placed],
      PaymentStage.claimToRecord => [
          patient,
          order,
          _Col('To claim', 2, (o) => o.totalLabel),
          placed,
        ],
      PaymentStage.awaitingPayment => [
          patient,
          order,
          payment,
          total,
          scheme,
          patientPays,
        ],
      PaymentStage.paid => [
          patient,
          order,
          _Col('Patient paid', 2, (o) => rands(o.patientPays)),
          _Col('Scheme paid', 2,
              (o) => o.isMedicalAid ? rands(o.schemePays) : 'Cash order'),
          _Col('Collected', 2, (o) => _when(o.updatedAt ?? o.createdAt)),
        ],
      PaymentStage.claimRejected => [
          patient,
          order,
          _Col('Patient owes', 2, (o) => rands(o.patientPays)),
          _Col('Reason', 3, (o) => o.rejectionReason ?? 'No reason given'),
        ],
      PaymentStage.cancelled => [
          patient,
          order,
          total,
          _Col('Reason', 3, (o) => o.rejectionReason ?? 'No reason given'),
        ],
    };
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// "16 Nov · 12:00".
  static String _when(DateTime? at) {
    if (at == null) return 'Date unknown';
    final l = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.day} ${_months[l.month - 1]} · ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _buildTable(_ViewModel vm) {
    final stage = _stage;
    final rows = vm.orders
        .where((o) => stage == null || o.paymentStage == stage)
        .where(_matches)
        .toList();
    final columns = _columnsFor(stage);
    // Narrower than this, the table scrolls sideways. 54 a share keeps the
    // whole table in view on a 1440 window beside the shared sidebar (310
    // wide since 2026-12-15).
    final minWidth =
        columns.fold<double>(0, (sum, c) => sum + c.flex * 54) + 80;
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Container(width: 11, color: _aqua),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: math.max(constraints.maxWidth, minWidth),
                    height: constraints.maxHeight,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                          decoration: const BoxDecoration(
                            border: Border(
                                bottom: BorderSide(color: Color(0xFFF3F4F6))),
                          ),
                          child: Row(
                            children: [
                              for (final c in columns)
                                Expanded(
                                  flex: c.flex,
                                  child: Text(
                                    c.title,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _textMuted,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 24),
                            ],
                          ),
                        ),
                        Expanded(child: _buildRows(vm, rows, columns)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRows(
      _ViewModel vm, List<PharmacyOrder> rows, List<_Col> columns) {
    if (!vm.loaded) {
      if (vm.error != null) {
        return _message(vm.error!, null, retry: vm.onRefresh);
      }
      return const Center(child: LogoLoader());
    }
    final q = _query.trim();
    if (rows.isEmpty && q.isNotEmpty) {
      return _message(
        _stage == null
            ? 'No orders match "$q".'
            : 'No orders in ${_stage!.label} match "$q".',
        null,
        key: const ValueKey('billing-no-match'),
      );
    }
    if (rows.isEmpty) {
      final (title, how) = _emptyNotes[_stage]!;
      return _message(title, how,
          key: ValueKey('billing-empty-${_stage?.name ?? 'all'}'));
    }
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final o = rows[index];
        return InkWell(
          key: ValueKey('billing-row-${o.id}'),
          onTap: () => context.go(
              AppRoutes.pharmacyOrderDetail.replaceFirst(':orderId', '${o.id}')),
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
            ),
            child: Row(
              children: [
                for (final (i, c) in columns.indexed)
                  Expanded(
                    flex: c.flex,
                    child: c.title == 'Status'
                        ? _StageDot(stage: o.paymentStage)
                        : Text(
                            c.cell(o),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: i == 0 ? 13 : 12,
                              fontWeight:
                                  i == 0 ? FontWeight.w600 : FontWeight.w400,
                              color: i == 0 ? _textDark : _cell,
                            ),
                          ),
                  ),
                const SizedBox(
                  width: 24,
                  child: Icon(Icons.chevron_right, size: 18, color: _textMuted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _message(String title, String? how,
          {VoidCallback? retry, Key? key}) =>
      Center(
        key: key,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _textMuted,
                  ),
                ),
                if (how != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    how,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF9CA3AF)),
                  ),
                ],
                if (retry != null)
                  TextButton(onPressed: retry, child: const Text('Try again')),
              ],
            ),
          ),
        ),
      );
}

/// The coloured dot and label for where an order stands for payment.
class _StageDot extends StatelessWidget {
  const _StageDot({required this.stage});
  final PaymentStage stage;

  @override
  Widget build(BuildContext context) {
    final colour = _stageColour(stage);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: colour),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(stage.label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: colour)),
        ),
      ],
    );
  }
}

class _ViewModel {
  _ViewModel({
    required this.orders,
    required this.loaded,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  factory _ViewModel.fromStore(Store<AppState> store) {
    final s = store.state.pharmacyOrdersState;
    return _ViewModel(
      orders: s.orders,
      loaded: s.hasLoadedOnce,
      loading: s.isLoading,
      error: s.errorMessage,
      onRefresh: () => store.dispatch(const LoadPharmacyOrdersAction()),
    );
  }

  final List<PharmacyOrder> orders;
  final bool loaded;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;
}
