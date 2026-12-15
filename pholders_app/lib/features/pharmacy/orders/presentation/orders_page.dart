import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../data/models/pharmacy_order.dart';
import '../redux/orders_actions.dart';
import 'order_actions.dart';
import 'order_detail_page.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/widgets/detail_header.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/page_search_field.dart';
import '../../../../shared/widgets/progress_track.dart';

/// Manage Orders: every order placed with this pharmacy, with what can be
/// done to each.
///
/// Opening an order does not leave the page: the table gives way to that
/// order's details and the track to its own steps, done ticked and the
/// current one dark. Its back arrow brings the table back. The order's
/// address, /pharmacy/orders/:orderId, shares this page, so a link or a
/// refresh opens it the same way.
///
/// A progress track down the left lists the steps an order goes through,
/// each with how many are at it; picking one opens those orders. The table
/// shows the columns that step needs: how the patient pays while it is new,
/// what they owe while it is prepared, how it reaches them once it is ready.
class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, this.openOrderId});

  /// The order shown in place of the table; null shows the table.
  final String? openOrderId;

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

/// From this width the track sits on the left; below, across the top.
const double _sideTrackWidth = 760;

/// A step on the track: the statuses it gathers, and what it says when empty.
class _Step {
  const _Step(this.id, this.label, this.statuses, this.colour, this.empty,
      {this.apart = false});
  final String id;
  final String label;

  /// Empty for All.
  final List<OrderStatus> statuses;
  final Color colour;
  final (String, String) empty;
  final bool apart;

  bool holds(PharmacyOrder order) =>
      statuses.isEmpty || statuses.contains(order.status);
}

class _OrdersPageState extends State<OrdersPage> {
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);
  static const Color _pendingOrange = Color(0xFFFBBF24);
  static const Color _processingBlue = Color(0xFF3B82F6);
  static const Color _claimPurple = Color(0xFF8B5CF6);
  static const Color _preparingOrange = Color(0xFFF97316);
  static const Color _readyGreen = Color(0xFF34D399);
  static const Color _doneGrey = Color(0xFF9CA3AF);
  static const Color _stoppedRed = Color(0xFFDC2626);

  /// The track, in the order an order moves along it. The claim steps are
  /// only for medical aid; Cancelled sits apart, as it can end any step.
  static const List<_Step> _steps = [
    _Step('all', 'All', [], ProgressTrack.allColour, (
      'No orders yet.',
      'When a patient sends a script to this pharmacy, the order appears '
          'here. Accept or decline it, then move it along the steps on the '
          'left until it is collected.',
    )),
    _Step('new', 'New', [OrderStatus.pending], _pendingOrange, (
      'No new orders.',
      'Orders patients have just placed wait here until you accept or '
          'decline them.',
    )),
    _Step('accepted', 'Accepted', [OrderStatus.accepted], _processingBlue, (
      'Nothing accepted right now.',
      'Orders move here once you accept them and quote a total. A '
          'medical-aid order then goes on to its claim.',
    )),
    _Step('awaitingClaim', 'Awaiting claim', [OrderStatus.awaitingClaim],
        _claimPurple, (
      'No claims waiting.',
      'Medical-aid orders wait here while their claim is with the scheme.',
    )),
    _Step('claimApproved', 'Claim approved', [OrderStatus.claimApproved],
        _claimPurple, (
      'No approved claims waiting.',
      'Medical-aid orders whose claim was approved wait here until you '
          'start preparing them.',
    )),
    _Step('claimRejected', 'Claim rejected', [OrderStatus.claimRejected],
        _stoppedRed, (
      'No rejected claims.',
      'Orders whose claim the scheme turned down wait here. The patient '
          'can still pay for them themselves.',
    )),
    _Step('preparing', 'Preparing', [OrderStatus.preparing], _preparingOrange, (
      'Nothing being prepared.',
      'Orders wait here while you prepare the medicine, until you mark '
          'them ready.',
    )),
    _Step('ready', 'Ready', [OrderStatus.ready], _readyGreen, (
      'Nothing ready.',
      'Orders you mark ready wait here until the patient collects them or '
          'they are delivered.',
    )),
    _Step('collected', 'Collected', [OrderStatus.pickedUp], _doneGrey, (
      'No completed orders.',
      'Orders appear here once the patient has collected them.',
    )),
    _Step('cancelled', 'Cancelled',
        [OrderStatus.cancelled, OrderStatus.rejected], _stoppedRed, (
      'Nothing cancelled.',
      'Orders you decline, or that are cancelled, are kept here.',
    ), apart: true),
  ];

  String _selected = 'all';

  /// What the header's search holds: it narrows the open step's rows.
  String _query = '';

  bool _matches(PharmacyOrder o) => matchesSearch(_query, [
        o.patientName,
        o.prescriptionNumber,
        '#${o.id}',
        o.patientPhone,
      ]);

  /// The open order's patient, as its details reported it: for an order
  /// the list has not loaded.
  String? _openName;

  @override
  void didUpdateWidget(OrdersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openOrderId != widget.openOrderId) _openName = null;
  }

  _Step get _step => _steps.firstWhere((step) => step.id == _selected);

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, _OrdersViewModel>(
      converter: _OrdersViewModel.fromStore,
      onInit: (store) => store.dispatch(const LoadPharmacyOrdersAction()),
      builder: (context, vm) => Scaffold(
        backgroundColor: const Color(0xFFE8F8F8),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(builder: (context, constraints) {
            final side = constraints.maxWidth >= _sideTrackWidth;
            final openId = widget.openOrderId;
            final table = openId == null
                ? _buildTable(vm)
                : OrderDetailPage(
                    key: ValueKey('order-detail-$openId'),
                    orderId: openId,
                    onChanged: vm.onRefresh,
                    onLoaded: (name) {
                      if (mounted) setState(() => _openName = name);
                    },
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(vm),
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

  Widget _buildHeader(_OrdersViewModel vm) {
    final openId = widget.openOrderId;
    // An open order is headed by its patient, with the way back and its
    // share, print and call buttons.
    if (openId != null) {
      String? name;
      for (final order in vm.orders) {
        if ('${order.id}' == openId) name = order.patientName;
      }
      return DetailHeader(
        title: name ?? _openName ?? '',
        titleKey: const ValueKey('order-title'),
        onBack: () => context.go(AppRoutes.pharmacyOrders),
      );
    }
    // The search sits beside the title, or under it on a narrow screen.
    final narrow = MediaQuery.sizeOf(context).width < 900;
    final search = PageSearchField(
      key: const ValueKey('orders-search'),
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
                'Manage Orders',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Every order patients have placed with this pharmacy. Open one to see just that order.',
                style: TextStyle(fontSize: 14, color: _textMuted),
              ),
            ],
          ),
        ),
        if (!narrow) ...[const SizedBox(width: 12), search],
        const SizedBox(width: 12),
        TextButton.icon(
          onPressed: vm.isLoading ? null : vm.onRefresh,
          icon: const Icon(Icons.refresh),
          label: Text(vm.isLoading ? 'Refreshing' : 'Refresh'),
        ),
      ],
    );
    if (!narrow) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, const SizedBox(height: 12), search],
    );
  }

  Widget _buildTrack(_OrdersViewModel vm, {bool across = false}) {
    final openId = widget.openOrderId;
    if (openId != null) return _buildOrderTrack(vm, openId, across: across);
    return ProgressTrack(
      keyPrefix: 'orders',
      across: across,
      selected: _selected,
      onSelect: (id) => setState(() => _selected = id),
      steps: [
        for (final step in _steps)
          TrackStep(
            id: step.id,
            label: step.label,
            colour: step.colour,
            apart: step.apart,
            count: vm.hasLoadedOnce ? vm.orders.where(step.holds).length : null,
          ),
      ],
    );
  }

  /// One order's own steps: those it has passed ticked, the one it is at
  /// dark. The claim steps show only for medical aid; an order that was
  /// cancelled or declined ends on that, apart from the rest.
  Widget _buildOrderTrack(_OrdersViewModel vm, String openId,
      {bool across = false}) {
    PharmacyOrder? order;
    for (final candidate in vm.orders) {
      if ('${candidate.id}' == openId) order = candidate;
    }
    final status = order?.status;
    final medicalAid = order?.isMedicalAid ?? false;
    final flow = [
      OrderStatus.pending,
      OrderStatus.accepted,
      if (medicalAid) ...[
        OrderStatus.awaitingClaim,
        status == OrderStatus.claimRejected
            ? OrderStatus.claimRejected
            : OrderStatus.claimApproved,
      ],
      OrderStatus.preparing,
      OrderStatus.ready,
      OrderStatus.pickedUp,
    ];
    final stopped =
        status == OrderStatus.cancelled || status == OrderStatus.rejected;
    // A stopped order got at least as far as being placed.
    final at = stopped ? 0 : flow.indexOf(status ?? OrderStatus.unknown);
    return ProgressTrack(
      keyPrefix: 'order',
      across: across,
      title: 'Order progress',
      selected: status?.wireName ?? '',
      onSelect: null,
      steps: [
        for (var i = 0; i < flow.length; i++)
          TrackStep(
            id: flow[i].wireName,
            label: flow[i].label,
            colour: _statusColour(flow[i]),
            done: stopped ? i == 0 : i < at,
          ),
        if (stopped)
          TrackStep(
            id: status!.wireName,
            label: status == OrderStatus.rejected ? 'Declined' : status.label,
            colour: _stoppedRed,
            apart: true,
          ),
      ],
    );
  }

  Widget _buildTable(_OrdersViewModel vm) {
    final step = _step;
    final orders = vm.orders.where(step.holds).where(_matches).toList();
    final columns = _columnsFor(step.id);
    // Narrower than this, the table scrolls sideways. 54 a share keeps the
    // whole table, Action buttons included, in view on a 1440 window beside
    // the shared sidebar (310 wide since 2026-12-15).
    final minWidth =
        columns.fold<double>(0, (sum, c) => sum + c.flex * 54) + 40;
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Container(width: 11, color: const Color(0xFF6DD0D8)),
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
                                bottom: BorderSide(color: Color(0xFFE5E7EB))),
                          ),
                          child: Row(
                            children: [
                              for (final column in columns)
                                Expanded(
                                  flex: column.flex,
                                  child: _ColumnHeader(column.title),
                                ),
                            ],
                          ),
                        ),
                        Expanded(child: _buildRows(vm, orders, columns)),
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
      _OrdersViewModel vm, List<PharmacyOrder> orders, List<_Col> columns) {
    if (vm.isLoading && !vm.hasLoadedOnce) {
      return const Center(child: LogoLoader());
    }
    if (vm.errorMessage != null && orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(vm.errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: vm.onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    if (orders.isEmpty && _query.trim().isNotEmpty) {
      return _noMatch(_query.trim(), _step.label);
    }
    if (orders.isEmpty) return _emptyNote(_step);
    return ListView.builder(
      itemCount: orders.length,
      itemBuilder: (context, index) {
        final order = orders[index];
        return InkWell(
          key: ValueKey('order-row-${order.id}'),
          onTap: () => context.go('/pharmacy/orders/${order.id}'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
            ),
            child: Row(
              children: [
                for (final column in columns)
                  Expanded(
                    flex: column.flex,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: column.cell(
                          order, vm.busyIds.contains(order.id)),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A search that found nothing on the open step.
  Widget _noMatch(String query, String step) => Center(
        key: const ValueKey('orders-no-match'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            step == 'All'
                ? 'No orders match "$query".'
                : 'No orders on $step match "$query".',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _textMuted),
          ),
        ),
      );

  /// What an empty step says: that it is empty, and in a lighter line what
  /// will appear there and how.
  Widget _emptyNote(_Step step) {
    final (title, how) = step.empty;
    return Center(
      key: ValueKey('orders-empty-${step.id}'),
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
              const SizedBox(height: 6),
              Text(
                how,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: _doneGrey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The columns each step shows, so each table carries what that step
  /// needs and nothing else.
  List<_Col> _columnsFor(String step) {
    final order = _Col('Order', 2, (o, _) => _text(o.reference, dark: true));
    final patient = _Col('Patient', 3,
        (o, _) => _text(o.patientName ?? 'Unknown patient', dark: true));
    final script = _Col(
        'Script', 3, (o, _) => _text(o.prescriptionNumber ?? 'No script number'));
    final placed = _Col('Placed', 2, (o, _) => _text(_when(o.createdAt)));
    final status = _Col('Status', 2,
        (o, _) => _StatusDot(color: _statusColour(o.status), label: o.status.label));
    final payment = _Col('Payment', 2,
        (o, _) => _StatusDot(
              color: o.isMedicalAid ? _processingBlue : _pendingOrange,
              label: o.isMedicalAid ? 'Medical aid' : 'Self-pay',
            ));
    final getting = _Col('Getting it', 2,
        (o, _) => _text(o.isDelivery ? 'Delivery' : 'Collect in store'));
    final total = _Col('Total', 2,
        (o, _) => _text(o.totalAmount == null ? 'Not quoted yet' : o.totalLabel));
    final due = _Col('Patient pays', 2,
        (o, _) => _text(o.totalAmount == null && o.patientResponsibility == null
            ? 'Not quoted yet'
            : o.dueLabel));
    final changed = _Col(
        'Last change', 2, (o, _) => _text(_when(o.updatedAt ?? o.createdAt)));
    final collected = _Col(
        'Collected', 2, (o, _) => _text(_when(o.updatedAt ?? o.createdAt)));
    final outcome = _Col('Outcome', 2,
        (o, _) => _StatusDot(color: _stoppedRed, label: o.status.label));
    final reason = _Col('Reason', 3,
        (o, _) => _text((o.rejectionReason ?? '').trim().isEmpty
            ? 'No reason given'
            : o.rejectionReason!));
    final action = _Col(
        'Action', 3, (o, busy) => OrderActionButtons(order: o, busy: busy));
    return switch (step) {
      'new' => [order, patient, script, placed, payment, getting, action],
      'accepted' => [order, patient, payment, total, due, action],
      'awaitingClaim' => [order, patient, script, total, changed, action],
      'claimApproved' => [order, patient, total, due, action],
      'claimRejected' => [order, patient, total, due, changed, action],
      'preparing' => [order, patient, script, getting, due, action],
      'ready' => [order, patient, getting, due, changed, action],
      'collected' => [order, patient, total, getting, collected],
      'cancelled' => [order, patient, script, outcome, reason, changed],
      _ => [order, patient, script, placed, status, action],
    };
  }

  static Widget _text(String text, {bool dark = false}) => Text(
        text,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, color: dark ? _textDark : _textMuted),
      );

  /// "16 Nov · 08:20", or a word rather than a blank when there is no date.
  static String _when(DateTime? at) {
    if (at == null) return 'Date unknown';
    final local = at.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${local.day} ${months[local.month - 1]} · '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  Color _statusColour(OrderStatus status) {
    if (status == OrderStatus.pending) return _pendingOrange;
    if (status == OrderStatus.ready) return _readyGreen;
    if (status == OrderStatus.awaitingClaim ||
        status == OrderStatus.claimApproved) {
      return _claimPurple;
    }
    if (status == OrderStatus.claimRejected ||
        status == OrderStatus.cancelled ||
        status == OrderStatus.rejected) {
      return _stoppedRed;
    }
    if (status == OrderStatus.preparing) return _preparingOrange;
    if (status.isTerminal) return _doneGrey;
    return _processingBlue;
  }
}

/// One column of the table: its heading, its share of the width, and what
/// each row shows in it (given the order and whether a change is in flight).
class _Col {
  const _Col(this.title, this.flex, this.cell);
  final String title;
  final int flex;
  final Widget Function(PharmacyOrder order, bool busy) cell;
}

class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF6B7280),
        ),
      );
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
          ),
        ],
      );
}

class _OrdersViewModel {
  const _OrdersViewModel({
    required this.orders,
    required this.isLoading,
    required this.hasLoadedOnce,
    required this.busyIds,
    required this.onRefresh,
    this.errorMessage,
  });

  factory _OrdersViewModel.fromStore(Store<AppState> store) {
    final state = store.state.pharmacyOrdersState;
    return _OrdersViewModel(
      orders: state.orders,
      isLoading: state.isLoading,
      hasLoadedOnce: state.hasLoadedOnce,
      busyIds: state.busyIds,
      errorMessage: state.errorMessage,
      onRefresh: () => store.dispatch(const LoadPharmacyOrdersAction()),
    );
  }

  final List<PharmacyOrder> orders;
  final bool isLoading;
  final bool hasLoadedOnce;
  final Set<int> busyIds;
  final String? errorMessage;
  final VoidCallback onRefresh;
}
