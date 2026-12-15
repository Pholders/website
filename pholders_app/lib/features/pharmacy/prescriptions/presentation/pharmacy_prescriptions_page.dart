import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/routing/app_routes.dart';
import '../../dispensing_queue/redux/dispensing_actions.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/redux/orders_actions.dart';
import '../data/pharmacy_script.dart';
import 'pharmacy_prescription_detail_page.dart';
import 'script_widgets.dart';
import '../../../../shared/utils/responsive_helper.dart';
import '../../../../shared/widgets/dashboard_frame.dart';
import '../../../../shared/widgets/script_number_text.dart';
import '../../../../shared/widgets/detail_header.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/page_search_field.dart';
import '../../../../shared/widgets/progress_track.dart';

/// Every script patients have claimed for this pharmacy, with where each one
/// is: the order its claim placed sets the step, and dispensing closes it.
///
/// A progress track down the left lists the steps a script goes through,
/// each with how many are at it; picking one opens those scripts. The table
/// shows the columns that step needs: what is owed while it is being
/// prepared, how it reaches the patient once it is ready, and so on.
///
/// Opening a script does not leave the page: the table gives way to its
/// details and the track to its own steps. Its address,
/// /pharmacy/prescriptions/:prescriptionId, shares this page.
class PharmacyPrescriptionsPage extends StatefulWidget {
  const PharmacyPrescriptionsPage({super.key, this.openPrescriptionId});

  /// The script shown in place of the table; null shows the table.
  final String? openPrescriptionId;

  @override
  State<PharmacyPrescriptionsPage> createState() =>
      _PharmacyPrescriptionsPageState();
}

/// From this width the track sits on the left; below, across the top.
const double _sideTrackWidth = 760;

class _PharmacyPrescriptionsPageState extends State<PharmacyPrescriptionsPage> {
  /// null is All.
  ScriptStage? _tab;

  /// The track, in the order a script moves along it. Closed sits apart at
  /// the end: a cancelled or declined order stops a script anywhere.
  static const _steps = <ScriptStage?>[
    null,
    ScriptStage.newScript,
    ScriptStage.accepted,
    ScriptStage.inProgress,
    ScriptStage.ready,
    ScriptStage.collected,
    ScriptStage.dispensed,
    ScriptStage.closed,
  ];

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, _ListViewModel>(
      distinct: true,
      converter: _ListViewModel.fromStore,
      onInit: (store) {
        store.dispatch(const LoadDispensingQueueAction());
        store.dispatch(const LoadPharmacyOrdersAction());
      },
      builder: (context, vm) {
        final rows = (_tab == null
                ? vm.scripts
                : vm.scripts.where((s) => s.stage == _tab))
            .where(_matches)
            .toList();
        return Scaffold(
          backgroundColor: DashboardFrame.panel,
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(builder: (context, constraints) {
              final side = constraints.maxWidth >= _sideTrackWidth;
              final openId = widget.openPrescriptionId;
              final table = openId == null
                  ? _buildTable(vm, rows)
                  : PharmacyPrescriptionDetailPage(
                      key: ValueKey('script-detail-$openId'),
                      prescriptionId: openId,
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
        );
      },
    );
  }

  /// What the header's search holds: it narrows the open step's rows.
  String _query = '';

  bool _matches(PharmacyScript row) => matchesSearch(_query, [
        row.script.patientName,
        row.script.number,
        row.script.diagnosis,
        row.script.patientEmail,
        row.script.patientPhone,
        for (final m in row.script.medicines) m.name,
      ]);

  Widget _buildHeader(_ListViewModel vm) {
    final openId = widget.openPrescriptionId;
    // An open script is headed by its patient, with the way back and its
    // share, print and call buttons.
    if (openId != null) {
      String name = '';
      for (final row in vm.scripts) {
        if ('${row.id}' == openId) name = row.script.patientName;
      }
      return DetailHeader(
        title: name,
        titleKey: const ValueKey('script-title'),
        titleStyle: ResponsiveHelper.isMobile(context)
            ? DashboardFrame.pageTitleStyle.copyWith(fontSize: 22)
            : DashboardFrame.pageTitleStyle,
        onBack: () => context.go(AppRoutes.pharmacyPrescriptions),
      );
    }
    // The search sits beside the title, or under it on a narrow screen.
    final narrow = MediaQuery.sizeOf(context).width < 900;
    final search = PageSearchField(
      key: const ValueKey('scripts-search'),
      hint: 'Search patient, script number or medicine',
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
                'Prescriptions',
                style: DashboardFrame.pageTitleStyle,
              ),
              SizedBox(height: 4),
              Text(
                'Scripts patients have claimed for this pharmacy',
                style: DashboardFrame.pageSubtitleStyle,
              ),
            ],
          ),
        ),
        if (!narrow) ...[search, const SizedBox(width: 16)],
        Text(
          'Total: ${vm.loaded ? vm.scripts.length : '–'}',
          key: const ValueKey('scripts-total'),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: scriptTextMuted,
          ),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: vm.loading ? null : vm.onRefresh,
          icon: const Icon(Icons.refresh, color: scriptTextMuted),
        ),
      ],
    );
    if (!narrow) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, const SizedBox(height: 12), search],
    );
  }

  /// The steps down the left (or across the top), each with its count.
  Widget _buildTrack(_ListViewModel vm, {bool across = false}) {
    final openId = widget.openPrescriptionId;
    if (openId != null) return _buildScriptTrack(vm, openId, across: across);
    return ProgressTrack(
      keyPrefix: 'scripts',
      across: across,
      selected: _tab?.name ?? 'all',
      onSelect: (id) => setState(() => _tab = id == 'all'
          ? null
          : ScriptStage.values.firstWhere((s) => s.name == id)),
      steps: [
        for (final step in _steps)
          TrackStep(
            id: step?.name ?? 'all',
            label: step?.label ?? 'All',
            colour: step == null ? ProgressTrack.allColour : stageColour(step),
            // Closed is not a step on the way: a cancelled or declined
            // order stops a script anywhere.
            apart: step == ScriptStage.closed,
            count: !vm.loaded
                ? null
                : step == null
                    ? vm.scripts.length
                    : vm.scripts.where((s) => s.stage == step).length,
          ),
      ],
    );
  }

  /// One script's own steps: those it has passed ticked, the one it is at
  /// dark. A closed one ends on Closed, apart from the rest.
  Widget _buildScriptTrack(_ListViewModel vm, String openId,
      {bool across = false}) {
    PharmacyScript? row;
    for (final candidate in vm.scripts) {
      if ('${candidate.id}' == openId) row = candidate;
    }
    final stage = row?.stage;
    final closed = stage == ScriptStage.closed;
    const flow = [
      ScriptStage.newScript,
      ScriptStage.accepted,
      ScriptStage.inProgress,
      ScriptStage.ready,
      ScriptStage.collected,
      ScriptStage.dispensed,
    ];
    final at = closed ? 0 : flow.indexOf(stage ?? ScriptStage.newScript);
    return ProgressTrack(
      keyPrefix: 'script',
      across: across,
      title: 'Prescription progress',
      selected: stage?.name ?? '',
      onSelect: null,
      steps: [
        for (var i = 0; i < flow.length; i++)
          TrackStep(
            id: flow[i].name,
            label: flow[i].label,
            colour: stageColour(flow[i]),
            done: closed ? i == 0 : i < at,
          ),
        if (closed)
          TrackStep(
            id: ScriptStage.closed.name,
            label: ScriptStage.closed.label,
            colour: stageColour(ScriptStage.closed),
            apart: true,
          ),
      ],
    );
  }

  Widget _buildTable(_ListViewModel vm, List<PharmacyScript> rows) {
    final columns = _columnsFor(_tab);
    // Narrower than this, the table scrolls sideways. 50 a share keeps the
    // whole table in view on a 1440 window beside the shared sidebar (310
    // wide) and inside the rounded panel.
    final minWidth = columns.fold<double>(0, (sum, c) => sum + c.flex * 50) + 48;
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Container(width: 11, color: scriptAqua),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: math.max(constraints.maxWidth, minWidth),
                    height: constraints.maxHeight,
                    child: Column(
                      children: [
                        _HeaderRow(columns: columns),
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
      _ListViewModel vm, List<PharmacyScript> rows, List<_Column> columns) {
    if (!vm.loaded) {
      if (vm.error != null) {
        return _message(vm.error!, null, retry: vm.onRefresh);
      }
      return const Center(child: LogoLoader());
    }
    if (rows.isEmpty && _query.trim().isNotEmpty) {
      final step = _tab?.label;
      return _message(
          step == null
              ? 'No scripts match "${_query.trim()}".'
              : 'No scripts on $step match "${_query.trim()}".',
          null);
    }
    if (rows.isEmpty) {
      final (title, how) = _emptyNotes[_tab]!;
      return _message(title, how);
    }
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) =>
          _ScriptRow(row: rows[index], columns: columns),
    );
  }

  /// What an empty step says: that it is empty, and in a lighter line what
  /// will appear there and how.
  static const Map<ScriptStage?, (String, String)> _emptyNotes = {
    null: (
      'No scripts yet.',
      'They appear here when a patient claims one for this pharmacy, and '
          'move along the steps on the left as their order is handled.',
    ),
    ScriptStage.newScript: (
      'Nothing is new right now.',
      'A script a patient has just claimed waits here until its order is '
          'accepted or declined.',
    ),
    ScriptStage.accepted: (
      'Nothing is accepted right now.',
      'Scripts move here once their order is accepted, and while a '
          'medical-aid claim is checked.',
    ),
    ScriptStage.inProgress: (
      'Nothing is in progress right now.',
      'Scripts whose medicine is being prepared wait here until the order '
          'is marked ready.',
    ),
    ScriptStage.ready: (
      'Nothing is ready right now.',
      'Scripts wait here once their order is ready, until the patient '
          'collects it or it is delivered.',
    ),
    ScriptStage.collected: (
      'Nothing is collected right now.',
      'Scripts the patient has collected wait here until you mark them '
          'dispensed.',
    ),
    ScriptStage.dispensed: (
      'Nothing is dispensed yet.',
      'Scripts you mark as dispensed are kept here. The prescribing doctor '
          'is told each time.',
    ),
    ScriptStage.closed: (
      'Nothing is closed.',
      'Scripts whose order was cancelled or declined are kept here.',
    ),
  };

  /// The columns each step shows, so each table carries what that step
  /// needs and nothing else.
  static List<_Column> _columnsFor(ScriptStage? step) {
    const patient = _Column('Patient', 3, _Cells.patient);
    const reference = _Column('Reference', 2, _Cells.reference);
    const medication = _Column('Medication', 3, _Cells.medication);
    const claimed = _Column('Claimed', 2, _Cells.claimed);
    const dispensedOn = _Column('Dispensed', 2, _Cells.dispensed);
    const status = _Column('Status', 3, _Cells.status);
    const payment = _Column('Payment', 2, _Cells.payment);
    const getting = _Column('Getting it', 2, _Cells.getting);
    const due = _Column('Patient pays', 2, _Cells.due);
    const notified = _Column('Patient told', 2, _Cells.notified);
    const updated = _Column('Last change', 2, _Cells.updated);
    const order = _Column('Order', 2, _Cells.orderStatus);
    final action = _Column('Action', 2, _Cells.action(step));
    return switch (step) {
      null => [patient, reference, medication, claimed, status, action],
      ScriptStage.newScript => [
          patient, reference, medication, claimed, payment, action
        ],
      ScriptStage.accepted => [
          patient, reference, medication, payment, due, action
        ],
      ScriptStage.inProgress => [
          patient, reference, medication, getting, due, action
        ],
      ScriptStage.ready => [patient, reference, getting, due, notified, action],
      ScriptStage.collected => [
          patient, reference, medication, updated, action
        ],
      ScriptStage.dispensed => [
          patient, reference, medication, dispensedOn, action
        ],
      ScriptStage.closed => [patient, reference, medication, order, updated, action],
    };
  }

  Widget _message(String title, String? how, {VoidCallback? retry}) => Center(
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
                    color: scriptTextMuted,
                  ),
                ),
                if (how != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    how,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: Color(0xFF9CA3AF),
                    ),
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

/// One column of the table: its heading, its share of the width, and what
/// each row shows in it.
class _Column {
  const _Column(this.title, this.flex, this.cell);
  final String title;
  final int flex;
  final Widget Function(BuildContext context, PharmacyScript row) cell;
}

/// What each column shows for a script.
abstract final class _Cells {
  static const _muted = TextStyle(fontSize: 13, color: scriptTextMuted);
  static const _dark = TextStyle(fontSize: 13, color: scriptTextDark);

  static Widget _text(String text, {TextStyle style = _muted}) =>
      Text(text, overflow: TextOverflow.ellipsis, style: style);

  static Widget patient(BuildContext context, PharmacyScript row) => Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x33309CA3),
              border: Border.all(color: scriptTeal, width: 1),
            ),
            child: const Icon(Icons.person, size: 14, color: scriptTeal),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              row.script.patientName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: scriptTextDark,
              ),
            ),
          ),
        ],
      );

  static Widget reference(BuildContext context, PharmacyScript row) =>
      ScriptNumberText(row.script.number, style: _muted);

  static Widget medication(BuildContext context, PharmacyScript row) =>
      _text(row.script.medicineSummary, style: _dark);

  /// The claim date. The dispense history sends none, so a dispensed
  /// script shows when it was dispensed instead, and says so.
  static Widget claimed(BuildContext context, PharmacyScript row) {
    final claimed = row.script.claimedAt?.toLocal();
    if (claimed != null) return _text(dayMonth(claimed));
    final dispensed = row.script.dispensedAt?.toLocal();
    return _text(dispensed == null ? '—' : 'Dispensed ${dayMonth(dispensed)}');
  }

  static Widget dispensed(BuildContext context, PharmacyScript row) {
    final at = row.script.dispensedAt?.toLocal();
    return _text(at == null ? '—' : dayMonth(at));
  }

  static Widget status(BuildContext context, PharmacyScript row) {
    final lastUpdate = row.lastUpdateSent;
    return Row(
      children: [
        Flexible(child: StageBadge(stage: row.stage)),
        if (lastUpdate != null) ...[
          const SizedBox(width: 6),
          PatientNotifiedBell(lastUpdate: lastUpdate),
        ],
      ],
    );
  }

  static Widget payment(BuildContext context, PharmacyScript row) {
    final order = row.order;
    return _text(order == null
        ? '—'
        : order.isMedicalAid
            ? 'Medical aid'
            : 'Self-pay');
  }

  static Widget getting(BuildContext context, PharmacyScript row) {
    final order = row.order;
    return _text(order == null
        ? '—'
        : order.isDelivery
            ? 'Delivery'
            : 'Collect in store');
  }

  static Widget due(BuildContext context, PharmacyScript row) =>
      _text(row.order?.dueLabel ?? '—', style: _dark);

  static Widget notified(BuildContext context, PharmacyScript row) {
    final lastUpdate = row.lastUpdateSent;
    if (lastUpdate == null) return _text('Not yet');
    return Row(
      children: [
        PatientNotifiedBell(lastUpdate: lastUpdate),
        const SizedBox(width: 6),
        Flexible(child: _text(lastUpdate)),
      ],
    );
  }

  static Widget updated(BuildContext context, PharmacyScript row) {
    final at = row.order?.updatedAt?.toLocal();
    return _text(at == null ? '—' : dayMonth(at));
  }

  static Widget orderStatus(BuildContext context, PharmacyScript row) =>
      _text(row.order?.status.label ?? '—');

  /// The way into the script, named for what this step is waiting on.
  static Widget Function(BuildContext, PharmacyScript) action(
      ScriptStage? step) {
    final label = switch (step) {
      ScriptStage.newScript => 'Review',
      ScriptStage.accepted || ScriptStage.inProgress => 'Update',
      ScriptStage.ready => 'Hand over',
      ScriptStage.collected => 'Dispense',
      _ => 'View',
    };
    return (context, row) => Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () => _open(context, row),
            borderRadius: BorderRadius.circular(25),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: scriptAqua,
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.black.withValues(alpha: 0.1)),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        );
  }
}

void _open(BuildContext context, PharmacyScript row) => context.go(AppRoutes
    .pharmacyPrescriptionDetail
    .replaceFirst(':prescriptionId', '${row.id}'));

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.columns});
  final List<_Column> columns;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          for (final column in columns)
            Expanded(flex: column.flex, child: _ColHeader(column.title)),
        ],
      ),
    );
  }
}

class _ScriptRow extends StatelessWidget {
  const _ScriptRow({required this.row, required this.columns});
  final PharmacyScript row;
  final List<_Column> columns;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: ValueKey('script-row-${row.id}'),
      onTap: () => _open(context, row),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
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
                  child: column.cell(context, row),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ColHeader extends StatelessWidget {
  const _ColHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: scriptTextMuted,
      ),
    );
  }
}

class _ListViewModel {
  _ListViewModel({
    required this.scripts,
    required this.loaded,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  factory _ListViewModel.fromStore(Store<AppState> store) {
    final dispensing = store.state.dispensingState;
    final orders = store.state.pharmacyOrdersState;
    return _ListViewModel(
      scripts: pharmacyScripts(store.state),
      // The scripts are the list; orders only colour it in, so the list
      // shows as soon as the scripts are in.
      loaded: dispensing.hasLoadedOnce,
      loading: dispensing.isLoading || orders.isLoading,
      error: dispensing.errorMessage,
      onRefresh: () {
        store.dispatch(const LoadDispensingQueueAction());
        store.dispatch(const LoadPharmacyOrdersAction());
      },
    );
  }

  final List<PharmacyScript> scripts;
  final bool loaded;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;

  @override
  bool operator ==(Object other) =>
      other is _ListViewModel &&
      other.loaded == loaded &&
      other.loading == loading &&
      other.error == error &&
      _sameScripts(other.scripts, scripts);

  static bool _sameScripts(List<PharmacyScript> a, List<PharmacyScript> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].stage != b[i].stage ||
          a[i].patientNotified != b[i].patientNotified) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(loaded, loading, error, scripts.length);
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "16 Nov".
String dayMonth(DateTime day) => '${day.day} ${_months[day.month - 1]}';
