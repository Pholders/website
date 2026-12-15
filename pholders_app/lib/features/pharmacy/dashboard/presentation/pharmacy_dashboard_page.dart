import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/widgets/dashboard_frame.dart';
import '../../../../shared/utils/greeting.dart';
import '../../dispensing_queue/data/models/claimed_prescription.dart';
import '../../dispensing_queue/redux/dispensing_actions.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/redux/orders_actions.dart';

/// Pharmacy Dashboard matching the Figma design (node 1610:357).
///
/// Everything on it comes from the server, through the same store slices
/// the Orders and Dispensing Queue pages use, so the counts here and the
/// lists there always agree:
/// 1. Date and greeting
/// 2. Counts: new orders, scripts to dispense, ready for pickup, dispensed
/// 3. Orders, newest first: those still in progress, or every order of a
///    day picked with the arrows or the calendar
/// 4. Incoming prescriptions: claimed scripts not yet dispensed
///
/// Orders and incoming prescriptions sit side by side, stacked only on a
/// narrow window. The page itself does not scroll: the two lists keep their
/// cards' shape and scroll inside them. Only a window too short for that
/// scrolls the whole page instead, so nothing is ever cut off.

// ─── Colors from Figma ─────────────────────────────────────────────────────
const Color _teal = Color(0xFF309CA3);
const Color _cardBg = Colors.white;
const Color _textDark = Color(0xFF000000);
const Color _textMuted = Color(0x66000000); // rgba(0,0,0,0.4)
const Color _textLight = Color(0x40000000); // rgba(0,0,0,0.25)
const Color _sectionBorder = Color(0xFF6DD0D8);
const Color _bgLight = Color(0x33309CA3); // rgba(109,208,216,0.2)

/// Below this height the cards cannot fit, so the page scrolls.
const double _minFixedHeight = 520;

/// From this width the orders and prescriptions sit side by side.
const double _sideBySideWidth = 900;

class PharmacyDashboardPage extends StatefulWidget {
  const PharmacyDashboardPage({super.key, this.today});

  /// Fixed by tests so the date line does not depend on the clock.
  final DateTime? today;

  @override
  State<PharmacyDashboardPage> createState() => _PharmacyDashboardPageState();
}

class _PharmacyDashboardPageState extends State<PharmacyDashboardPage> {
  /// The day whose orders are listed; null lists every order in progress.
  DateTime? _day;

  DateTime get _today {
    final now = widget.today ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _setDay(DateTime? day) => setState(
      () => _day = day == null ? null : DateTime(day.year, day.month, day.day));

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? _today,
      firstDate: DateTime(2020),
      lastDate: _today.add(const Duration(days: 365)),
      helpText: 'Show orders for',
    );
    if (picked != null) _setDay(picked);
  }

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, _DashboardViewModel>(
      distinct: true,
      converter: _DashboardViewModel.fromStore,
      onInit: (store) {
        store.dispatch(const LoadPharmacyOrdersAction());
        store.dispatch(const LoadDispensingQueueAction());
      },
      // On the doctor's frame: one pale panel on white, the cards inside.
      builder: (context, vm) => Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(builder: (context, window) {
          final compact = window.maxWidth < 860;
          return Padding(
            padding: DashboardFrame.outerPadding(compact: compact),
            child: DecoratedBox(
              decoration: DashboardFrame.panelDecoration,
              child: Padding(
                padding: DashboardFrame.innerPadding(compact: compact),
                child: _panelContents(context, vm, compact: compact),
              ),
            ),
          );
        }),
      ),
    );
  }

  /// [compact] scrolls the whole panel, as the doctor's does on a narrow
  /// screen: the lists keep a usable height instead of sharing what is left.
  Widget _panelContents(BuildContext context, _DashboardViewModel vm,
      {required bool compact}) {
    return LayoutBuilder(builder: (context, constraints) {
      const padding = EdgeInsets.zero;
      final top = [
        _buildDateAndGreeting(vm),
        const SizedBox(height: 16),
        _buildStatsSection(vm),
        const SizedBox(height: 12),
      ];
      final orders = _buildOrdersSection(context, vm);
      final scripts = _buildIncomingPrescriptionsSection(context, vm);
      final sideBySide = constraints.maxWidth >= _sideBySideWidth;
      final pair = sideBySide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: orders),
                const SizedBox(width: 10),
                Expanded(child: scripts),
              ],
            )
          : null;

      if (compact || constraints.maxHeight < _minFixedHeight) {
        return SingleChildScrollView(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...top,
              if (pair != null)
                SizedBox(height: 400, child: pair)
              else ...[
                SizedBox(height: 360, child: orders),
                const SizedBox(height: 10),
                SizedBox(height: 300, child: scripts),
              ],
            ],
          ),
        );
      }
      return Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...top,
            if (pair != null)
              Expanded(child: pair)
            else ...[
              Expanded(flex: 5, child: orders),
              const SizedBox(height: 10),
              Expanded(flex: 4, child: scripts),
            ],
          ],
        ),
      );
    });
  }

  // ─── Date + Greeting ─────────────────────────────────────────────────────
  Widget _buildDateAndGreeting(_DashboardViewModel vm) {
    final name = vm.userName?.trim() ?? '';
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(longDate(widget.today ?? DateTime.now()),
            style: DashboardFrame.dateStyle),
        const SizedBox(height: 6),
        Text(
          '${timeOfDayGreeting()} ${name.isEmpty ? 'there' : name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardFrame.greetingStyle,
        ),
        if (vm.error != null) ...[
          const SizedBox(height: 6),
          Text(
            vm.error!,
            key: const ValueKey('dashboard-error'),
            style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
          ),
        ],
      ],
    );

    // New orders are what waits on the pharmacy, as bookings wait on the
    // doctor: the bar opens Orders, where they are accepted.
    final waiting = vm.ordersLoaded ? vm.newOrders : 0;
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (waiting > 0)
          DashboardAlertBar(
            key: const ValueKey('dashboard-alert'),
            text: waiting == 1
                ? '1 new order is waiting for you to accept'
                : '$waiting new orders are waiting for you to accept',
            onTap: () => context.go(AppRoutes.pharmacyOrders),
          )
        else
          const SizedBox(height: 26),
        const SizedBox(height: 4),
        IconButton(
          key: const ValueKey('dashboard-refresh'),
          tooltip: 'Refresh dashboard',
          onPressed: vm.loading ? null : vm.onRefresh,
          icon: vm.loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.black54),
                )
              : const Icon(Icons.refresh_rounded,
                  size: 26, color: Colors.black),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Expanded(child: title), actions],
        );
      },
    );
  }

  // ─── Stats Section ───────────────────────────────────────────────────────
  Widget _buildStatsSection(_DashboardViewModel vm) {
    String count(int value, bool loaded) => loaded ? '$value' : '–';
    final items = [
      _buildStatItem(
        'New Orders',
        count(vm.newOrders, vm.ordersLoaded),
        'Waiting to be accepted',
        'assets/black-pill-icon.png',
      ),
      _buildStatItem(
        'Pending Dispensing',
        count(vm.awaiting.length, vm.scriptsLoaded),
        'Claimed, not yet dispensed',
        'assets/dispensing-icon.png',
      ),
      _buildStatItem(
        'Ready for Pickup',
        count(vm.readyForPickup, vm.ordersLoaded),
        'Awaiting collection',
        'assets/pickup-icon.png',
      ),
      _buildStatItem(
        'Completed',
        count(vm.dispensedCount, vm.scriptsLoaded),
        'Scripts dispensed',
        'assets/completed-icon.png',
      ),
    ];
    Widget row(List<Widget> cells) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0) _buildVerticalDivider(),
                Expanded(child: cells[i]),
              ],
            ],
          ),
        );
    // On a phone four in a row leave each too narrow to read: two by two.
    // Decided outside the card, which sizes itself to what it holds.
    return LayoutBuilder(
      builder: (context, constraints) => _card(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        child: constraints.maxWidth < 560
            ? Column(
                children: [
                  row(items.sublist(0, 2)),
                  const Divider(height: 20, color: Color(0xFFE5E7EB)),
                  row(items.sublist(2)),
                ],
              )
            : row(items),
      ),
    );
  }

  /// One figure, in the doctor's stat style: icon in a pale circle, the
  /// label, the number large and light, and what it counts underneath.
  Widget _buildStatItem(
      String label, String value, String subtitle, String iconAsset) {
    return Column(
      key: ValueKey('dashboard-stat-$label'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          padding: const EdgeInsets.all(9),
          decoration: const BoxDecoration(
            color: Color(0xFFE0F4F5),
            shape: BoxShape.circle,
          ),
          child: Image.asset(iconAsset, width: 20, height: 20),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Colors.black),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w400,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: DashboardFrame.muted),
        ),
      ],
    );
  }

  Widget _buildVerticalDivider() {
    return Container(
      width: 1,
      color: const Color(0xFFE5E7EB),
      margin: const EdgeInsets.symmetric(horizontal: 8),
    );
  }

  // ─── Orders Section ──────────────────────────────────────────────────────
  Widget _buildOrdersSection(BuildContext context, _DashboardViewModel vm) {
    final day = _day;
    final orders = day == null ? vm.openOrders : vm.ordersOn(day);
    final Widget body;
    if (!vm.ordersLoaded) {
      body = _placeholder('Loading orders…');
    } else if (orders.isEmpty) {
      body = _emptyNote(
        key: 'dashboard-orders-empty',
        title: day == null
            ? 'No orders in progress.'
            : 'No orders on ${fullDate(day)}.',
        how: day == null
            ? 'When a patient sends a script to this pharmacy, the order '
                'appears here, newest first, and stays until it is collected.'
            : 'Orders placed that day appear here. Use the arrows or the '
                'calendar to look at another day.',
      );
    } else {
      // Newest first, under a heading for each day.
      final items = <Widget>[];
      String? lastDay;
      for (final order in orders) {
        final created = order.createdAt?.toLocal();
        final label = created == null ? 'Date unknown' : _dayHeading(created);
        if (label != lastDay) {
          items.add(_buildDayHeading(label, first: lastDay == null));
          lastDay = label;
        } else {
          items.add(const SizedBox(height: 6));
        }
        items.add(_buildOrderTimelineItem(context, order));
      }
      body = ListView(
        key: const ValueKey('dashboard-orders-list'),
        padding: EdgeInsets.zero,
        children: items,
      );
    }
    return _card(
      fill: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: 'assets/orders-icon.png',
            title: 'Orders',
            trailing: _seeAll(context, AppRoutes.pharmacyOrders,
                key: 'dashboard-all-orders', label: 'Manage orders'),
          ),
          const SizedBox(height: 8),
          _buildDayPicker(),
          const SizedBox(height: 8),
          Expanded(child: body),
        ],
      ),
    );
  }

  /// "‹ [📅 9 Dec 2026] › All open": a day back or forward, the calendar for
  /// any day, and back to every order still in progress.
  Widget _buildDayPicker() {
    final day = _day;
    final base = day ?? _today;
    Widget arrow(IconData icon, String key, int step, String tip) => IconButton(
          key: ValueKey(key),
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: _teal,
          onPressed: () => _setDay(day == null && step < 0
              ? _today.add(Duration(days: step))
              : day == null
                  ? _today
                  : base.add(Duration(days: step))),
          icon: Icon(icon),
        );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      children: [
        arrow(Icons.chevron_left, 'dashboard-day-previous', -1, 'Previous day'),
        InkWell(
          key: const ValueKey('dashboard-day-calendar'),
          onTap: _pickDay,
          borderRadius: BorderRadius.circular(25),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _bgLight,
              borderRadius: BorderRadius.circular(25),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_month, size: 15, color: _teal),
                const SizedBox(width: 6),
                Text(
                  day == null
                      ? 'All in progress'
                      : day == _today
                          ? 'Today, ${fullDate(day)}'
                          : '${_weekdays[day.weekday - 1]}, ${fullDate(day)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _teal,
                    fontFamily: 'Sora',
                  ),
                ),
              ],
            ),
          ),
        ),
        arrow(Icons.chevron_right, 'dashboard-day-next', 1, 'Next day'),
        if (day != null)
          TextButton(
            key: const ValueKey('dashboard-day-clear'),
            onPressed: () => _setDay(null),
            child: const Text(
              'All in progress',
              style: TextStyle(fontSize: 11, color: _teal, fontFamily: 'Sora'),
            ),
          ),
      ],
    );
  }

  /// "Today · 16 Nov 2026", "Yesterday · 15 Nov 2026" or
  /// "Saturday · 14 Nov 2026".
  String _dayHeading(DateTime at) {
    final day = DateTime(at.year, at.month, at.day);
    final name = day == _today
        ? 'Today'
        : day == _today.subtract(const Duration(days: 1))
            ? 'Yesterday'
            : _weekdays[day.weekday - 1];
    return '$name · ${fullDate(day)}';
  }

  Widget _buildDayHeading(String label, {required bool first}) {
    return Padding(
      key: ValueKey('dashboard-day-heading-$label'),
      padding: EdgeInsets.only(top: first ? 0 : 10, bottom: 4),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: DashboardFrame.muted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Container(height: 1, color: const Color(0xFFE5E7EB))),
        ],
      ),
    );
  }

  Widget _buildOrderTimelineItem(BuildContext context, PharmacyOrder order) {
    final tone = _orderTone(order.status);
    final accent = _toneColour(tone);
    final created = order.createdAt?.toLocal();
    return InkWell(
      key: ValueKey('dashboard-order-${order.id}'),
      onTap: () => context.go(AppRoutes.pharmacyOrderDetail
          .replaceFirst(':orderId', '${order.id}')),
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Time, on the timeline
          SizedBox(
            width: 44,
            child: Text(
              created == null ? '' : clockTime(created),
              style: const TextStyle(fontSize: 11, color: DashboardFrame.muted),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
          ),
          Container(width: 22, height: 1, color: const Color(0xFFD5E6E8)),
          // The card: light mint with a status edge, as the doctor's
          // appointment cards are, and dark text.
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                color: _rowBg,
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      Container(width: 4, color: accent),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      order.patientName ?? 'Patient',
                                      overflow: TextOverflow.ellipsis,
                                      style: _nameStyle,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        order.reference,
                                        if (order.prescriptionNumber != null)
                                          shortScriptNumber(
                                              order.prescriptionNumber!),
                                      ].join(' · '),
                                      overflow: TextOverflow.ellipsis,
                                      style: _detailStyle,
                                    ),
                                    const SizedBox(height: 6),
                                    StatusChip(
                                        label: order.status.label, tone: tone),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    created == null ? '' : shortDate(created),
                                    style: _detailStyle,
                                  ),
                                  const SizedBox(height: 6),
                                  _pill('Open'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What an order's status means, for its colour.
  static StatusTone _orderTone(OrderStatus status) => switch (status) {
        OrderStatus.pending => StatusTone.waiting,
        OrderStatus.ready || OrderStatus.pickedUp => StatusTone.done,
        OrderStatus.claimRejected ||
        OrderStatus.rejected ||
        OrderStatus.cancelled =>
          StatusTone.problem,
        OrderStatus.unknown => StatusTone.closed,
        _ => StatusTone.active,
      };

  /// The card edge and timeline dot for a [tone], matching its chip.
  static Color _toneColour(StatusTone tone) => switch (tone) {
        StatusTone.waiting => const Color(0xFFF5A623),
        StatusTone.active => const Color(0xFF2E9FA5),
        StatusTone.done => const Color(0xFF1E8E4F),
        StatusTone.problem => const Color(0xFFD10000),
        StatusTone.closed => const Color(0xFF9AA7A9),
      };

  static const Color _rowBg = Color(0xFFF1F9FA);
  static const TextStyle _nameStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: Colors.black,
  );
  static const TextStyle _detailStyle =
      TextStyle(fontSize: 12, color: Color(0xFF5F6F71));

  // ─── Incoming Prescriptions Section ──────────────────────────────────────
  Widget _buildIncomingPrescriptionsSection(
      BuildContext context, _DashboardViewModel vm) {
    final scripts = vm.awaiting;
    return _card(
      fill: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: 'assets/incoming-prescriptions-icon.png',
            title: 'Incoming Prescriptions',
            trailing: _seeAll(context, AppRoutes.pharmacyDispensingQueue,
                key: 'dashboard-all-scripts'),
          ),
          const SizedBox(height: 8),
          if (!vm.scriptsLoaded)
            _placeholder('Loading prescriptions…')
          else if (scripts.isEmpty)
            Expanded(
              child: _emptyNote(
                key: 'dashboard-scripts-empty',
                title: 'No claimed prescriptions waiting.',
                how: 'When a patient claims a script at this pharmacy, it '
                    'appears here until it is dispensed.',
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                key: const ValueKey('dashboard-scripts-list'),
                padding: EdgeInsets.zero,
                itemCount: scripts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, i) =>
                    _buildPrescriptionRow(context, scripts[i]),
              ),
            ),
        ],
      ),
    );
  }

  /// One claimed script, laid out like an order row so the two cards read
  /// alike side by side: who, which medicine, which script and when it was
  /// claimed, and the way to dispense it.
  Widget _buildPrescriptionRow(
      BuildContext context, ClaimedPrescription script) {
    final claimed = script.claimedAt?.toLocal();
    return Container(
      key: ValueKey('dashboard-script-${script.id}'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: _rowBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          // Initials, as the doctor's patient lists show them.
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFF2E9FA5),
            child: Text(
              _initials(script.patientName),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  script.patientName,
                  overflow: TextOverflow.ellipsis,
                  style: _nameStyle,
                ),
                const SizedBox(height: 3),
                Text(
                  script.medicineSummary,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: Color(0xFF2F3B3D)),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Tooltip(
                      message: script.number,
                      child: Text(
                        shortScriptNumber(script.number),
                        style: _detailStyle,
                      ),
                    ),
                    if (claimed != null)
                      Flexible(
                        child: Text(
                          ' · Claimed ${fullDate(claimed)} · '
                          '${clockTime(claimed)}',
                          overflow: TextOverflow.ellipsis,
                          style: _detailStyle,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => context.go(AppRoutes.pharmacyPrescriptionDetail
                .replaceFirst(':prescriptionId', '${script.id}')),
            borderRadius: BorderRadius.circular(25),
            child: _pill('Dispense', solid: true),
          ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return '$first$last'.toUpperCase();
  }

  // ─── Shared pieces ───────────────────────────────────────────────────────

  /// A white card with the teal edge. With [fill] it takes the height it is
  /// given, so a list inside can scroll; without, it hugs its content.
  Widget _card({
    required EdgeInsets padding,
    required Widget child,
    bool fill = false,
  }) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(width: 11, color: _sectionBorder),
        Expanded(child: Padding(padding: padding, child: child)),
      ],
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(25),
        ),
        child: fill ? row : IntrinsicHeight(child: row),
      ),
    );
  }

  Widget _sectionHeader({
    required String icon,
    required String title,
    required Widget trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 39,
          height: 34,
          decoration: BoxDecoration(
            color: _bgLight,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Image.asset(icon, width: 21, height: 21),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _textDark,
              fontFamily: 'Sora',
            ),
          ),
        ),
        trailing,
      ],
    );
  }

  Widget _seeAll(BuildContext context, String route,
      {required String key, String label = 'See all'}) {
    return TextButton(
      key: ValueKey(key),
      onPressed: () => context.go(route),
      child: Text(
        label,
        // The doctor's "View all": teal, at a size that reads as a link.
        style: const TextStyle(
            fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF2E9FA5)),
      ),
    );
  }

  /// What an empty card says: that it is empty, and in a lighter line what
  /// will appear in it and how. Centred in the card, which keeps its size.
  Widget _emptyNote({
    required String key,
    required String title,
    required String how,
  }) =>
      Center(
        key: ValueKey(key),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _textMuted,
                  fontFamily: 'Sora',
                ),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  how,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: _textLight,
                    fontFamily: 'Sora',
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _placeholder(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          text,
          style: const TextStyle(
              fontSize: 11, color: _textMuted, fontFamily: 'Sora'),
        ),
      );

  /// [solid] for the main action (Dispense): teal with white text. Else
  /// the doctor's pale pill with teal text (Open).
  Widget _pill(String label, {bool solid = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: solid ? const Color(0xFF2E9FA5) : const Color(0xFFE0F4F5),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: solid ? Colors.white : const Color(0xFF2E9FA5),
        ),
      ),
    );
  }
}

// ─── View model ─────────────────────────────────────────────────────────────

class _DashboardViewModel {
  _DashboardViewModel({
    required this.userName,
    required this.orders,
    required this.awaiting,
    required this.dispensedCount,
    required this.ordersLoaded,
    required this.scriptsLoaded,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  factory _DashboardViewModel.fromStore(Store<AppState> store) {
    final orders = store.state.pharmacyOrdersState;
    final scripts = store.state.dispensingState;
    return _DashboardViewModel(
      userName: store.state.authState.userName,
      orders: orders.orders,
      awaiting: scripts.awaiting,
      dispensedCount: scripts.dispensed.length,
      ordersLoaded: orders.hasLoadedOnce,
      scriptsLoaded: scripts.hasLoadedOnce,
      loading: orders.isLoading || scripts.isLoading,
      error: orders.errorMessage ?? scripts.errorMessage,
      onRefresh: () {
        store.dispatch(const LoadPharmacyOrdersAction());
        store.dispatch(const LoadDispensingQueueAction());
      },
    );
  }

  final String? userName;
  final List<PharmacyOrder> orders;
  final List<ClaimedPrescription> awaiting;
  final int dispensedCount;
  final bool ordersLoaded;
  final bool scriptsLoaded;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;

  int get newOrders =>
      orders.where((o) => o.status == OrderStatus.pending).length;

  int get readyForPickup =>
      orders.where((o) => o.status == OrderStatus.ready).length;

  /// Orders still moving, newest first.
  List<PharmacyOrder> get openOrders {
    final open = orders.where((o) => !o.status.isTerminal).toList();
    open.sort((a, b) {
      final left = a.createdAt;
      final right = b.createdAt;
      if (left == null || right == null) return 0;
      return right.compareTo(left);
    });
    return open;
  }

  /// Every order placed on [day], whatever its status, newest first.
  List<PharmacyOrder> ordersOn(DateTime day) {
    final list = orders.where((o) {
      final at = o.createdAt?.toLocal();
      return at != null &&
          at.year == day.year &&
          at.month == day.month &&
          at.day == day.day;
    }).toList();
    list.sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    return list;
  }

  @override
  bool operator ==(Object other) =>
      other is _DashboardViewModel &&
      other.userName == userName &&
      identical(other.orders, orders) &&
      identical(other.awaiting, awaiting) &&
      other.dispensedCount == dispensedCount &&
      other.ordersLoaded == ordersLoaded &&
      other.scriptsLoaded == scriptsLoaded &&
      other.loading == loading &&
      other.error == error;

  @override
  int get hashCode => Object.hash(userName, orders, awaiting, dispensedCount,
      ordersLoaded, scriptsLoaded, loading, error);
}

// ─── Formatting ─────────────────────────────────────────────────────────────

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _ordinal(int day) {
  if (day >= 11 && day <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

/// "Monday, 16th November", as the Figma header reads.
String longDate(DateTime day) =>
    '${_weekdays[day.weekday - 1]}, ${_ordinal(day.day)} ${_months[day.month - 1]}';

/// "16 Nov".
String shortDate(DateTime day) =>
    '${day.day} ${_months[day.month - 1].substring(0, 3)}';

/// "16 Nov 2026".
String fullDate(DateTime day) => '${shortDate(day)} ${day.year}';

/// "08:20".
String clockTime(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// A script number short enough to read in a list: "RX-…77E77B00" for the
/// long generated ones, whose end is the part that tells them apart. Short
/// numbers are shown whole.
String shortScriptNumber(String number) {
  if (number.length <= 14) return number;
  final dash = number.indexOf('-');
  final prefix = dash > 0 && dash <= 4 ? number.substring(0, dash + 1) : '';
  return '$prefix…${number.substring(number.length - 8)}';
}
