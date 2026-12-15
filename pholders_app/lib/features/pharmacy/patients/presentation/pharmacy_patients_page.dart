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
import '../../dispensing_queue/redux/dispensing_actions.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/redux/orders_actions.dart';
import '../../prescriptions/data/pharmacy_script.dart';
import '../../prescriptions/presentation/script_widgets.dart';
import '../data/pharmacy_patient.dart';

/// Below this width the track runs across the top instead of down the left.
const double _sideTrackWidth = 760;

/// A group on the track: who it gathers, and what it says when empty.
class _Group {
  const _Group(this.id, this.label, this.colour, this.holds, this.empty);
  final String id;
  final String label;
  final Color colour;
  final bool Function(PharmacyPatient) holds;
  final (String, String) empty;
}

final _groups = <_Group>[
  _Group('all', 'All', ProgressTrack.allColour, (_) => true, (
    'No patients yet.',
    'A patient appears here once they send this pharmacy a prescription or '
        'an order.',
  )),
  _Group('open', 'Open orders', stageColour(ScriptStage.accepted),
      (p) => p.openOrders > 0, (
    'Nobody has an order under way.',
    'Patients with an order you have not finished appear here.',
  )),
  _Group('awaiting', 'Awaiting medicine', stageColour(ScriptStage.newScript),
      (p) => p.awaiting > 0, (
    'Nobody is waiting for medicine.',
    'Patients whose claimed script is not yet dispensed appear here.',
  )),
  _Group('dispensed', 'Dispensed', stageColour(ScriptStage.dispensed),
      (p) => p.dispensed > 0, (
    'Nothing dispensed yet.',
    'Patients appear here once you dispense a script for them.',
  )),
];

/// The pharmacy's patients: everyone who has sent it a script or an order,
/// in a table, with a track down the left to narrow them and a search that
/// searches the group that is open. A row opens the patient's newest script,
/// or their newest order when they have no script here.
///
/// It was a blank page.
class PharmacyPatientsPage extends StatefulWidget {
  const PharmacyPatientsPage({super.key});

  @override
  State<PharmacyPatientsPage> createState() => _PharmacyPatientsPageState();
}

class _PharmacyPatientsPageState extends State<PharmacyPatientsPage> {
  String _groupId = 'all';
  String _query = '';

  _Group get _group => _groups.firstWhere((g) => g.id == _groupId);

  bool _matches(PharmacyPatient p) => matchesSearch(_query, [
        p.name,
        p.email,
        p.phone,
        for (final s in p.scripts) s.script.number,
        for (final s in p.scripts)
          for (final m in s.script.medicines) m.name,
      ]);

  @override
  Widget build(BuildContext context) {
    return StoreConnector<AppState, _ViewModel>(
      converter: _ViewModel.fromStore,
      onInit: (store) {
        store.dispatch(const LoadDispensingQueueAction());
        store.dispatch(const LoadPharmacyOrdersAction());
      },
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
      key: const ValueKey('patients-search'),
      hint: 'Search name, contact, script or medicine',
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
                'Patients',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: scriptTextDark,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Everyone who has sent this pharmacy a script or an order',
                style: TextStyle(fontSize: 14, color: scriptTextMuted),
              ),
            ],
          ),
        ),
        if (!narrow) ...[search, const SizedBox(width: 16)],
        Text(
          'Total: ${vm.loaded ? vm.patients.length : '–'}',
          key: const ValueKey('patients-total'),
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

  Widget _buildTrack(_ViewModel vm, {bool across = false}) {
    return ProgressTrack(
      keyPrefix: 'patients',
      across: across,
      selected: _groupId,
      onSelect: (id) => setState(() => _groupId = id),
      steps: [
        for (final group in _groups)
          TrackStep(
            id: group.id,
            label: group.label,
            colour: group.colour,
            count: vm.loaded ? vm.patients.where(group.holds).length : null,
          ),
      ],
    );
  }

  Widget _buildTable(_ViewModel vm) {
    final rows =
        vm.patients.where(_group.holds).where(_matches).toList();
    // Narrower than this, the table scrolls sideways. 54 a share keeps the
    // whole table in view on a 1440 window beside the shared sidebar (310
    // wide since 2026-12-15).
    final minWidth = _columns.fold<double>(0, (sum, c) => sum + c.$2 * 54) + 80;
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                          decoration: const BoxDecoration(
                            border: Border(
                                bottom: BorderSide(color: Color(0xFFF3F4F6))),
                          ),
                          child: Row(
                            children: [
                              for (final (title, flex) in _columns)
                                Expanded(
                                  flex: flex,
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: scriptTextMuted,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 24),
                            ],
                          ),
                        ),
                        Expanded(child: _buildRows(vm, rows)),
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

  static const _columns = [
    ('Patient', 3),
    ('Contact', 3),
    ('Prescriptions', 2),
    ('Open orders', 2),
    ('Last activity', 2),
    ('Latest', 2),
  ];

  Widget _buildRows(_ViewModel vm, List<PharmacyPatient> rows) {
    if (!vm.loaded) {
      if (vm.error != null) {
        return _message(vm.error!, null, retry: vm.onRefresh);
      }
      return const Center(child: LogoLoader());
    }
    if (rows.isEmpty && _query.trim().isNotEmpty) {
      final q = _query.trim();
      return _message(
        _groupId == 'all'
            ? 'No patients match "$q".'
            : 'No patients in ${_group.label} match "$q".',
        null,
        key: const ValueKey('patients-no-match'),
      );
    }
    if (rows.isEmpty) {
      final (title, how) = _group.empty;
      return _message(title, how,
          key: ValueKey('patients-empty-${_group.id}'));
    }
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) => _PatientRow(patient: rows[index]),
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
                    color: scriptTextMuted,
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

class _PatientRow extends StatelessWidget {
  const _PatientRow({required this.patient});
  final PharmacyPatient patient;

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

  /// Their newest script, or their newest order with no script here.
  String? get _opens {
    final script = patient.latestScript;
    if (script != null) {
      return AppRoutes.pharmacyPrescriptionDetail
          .replaceFirst(':prescriptionId', '${script.id}');
    }
    final order = patient.latestOrder;
    if (order != null) {
      return AppRoutes.pharmacyOrderDetail
          .replaceFirst(':orderId', '${order.id}');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    const cell = TextStyle(fontSize: 12, color: Color(0xFF4B5563));
    final p = patient;
    final initials = p.name
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final contact = [p.email, p.phone].whereType<String>().toList();
    final scripts = p.scripts.length;
    final stage = p.latestStage;
    final opens = _opens;

    return InkWell(
      key: ValueKey('patient-row-${p.key}'),
      onTap: opens == null ? null : () => context.go(opens),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0x33309CA3),
                      shape: BoxShape.circle,
                      border: Border.all(color: scriptTeal, width: 1.2),
                    ),
                    child: Text(
                      initials.isEmpty ? '?' : initials,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scriptTeal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      p.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scriptTextDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: contact.isEmpty
                    ? const [Text('No contact details', style: cell)]
                    : [
                        for (final line in contact)
                          Text(line,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: cell),
                      ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                scripts == 0
                    ? 'None here'
                    : p.awaiting == 0
                        ? '$scripts'
                        : '$scripts · ${p.awaiting} waiting',
                style: cell,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                p.openOrders == 0 ? 'None' : '${p.openOrders}',
                style: cell,
              ),
            ),
            Expanded(flex: 2, child: Text(_when(p.lastActivity), style: cell)),
            Expanded(
              flex: 2,
              child: stage != null
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: StageBadge(stage: stage),
                    )
                  : Text(
                      p.latestOrder?.status.label ?? 'Nothing yet',
                      style: cell,
                    ),
            ),
            SizedBox(
              width: 24,
              child: opens == null
                  ? null
                  : const Icon(Icons.chevron_right,
                      size: 18, color: scriptTextMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewModel {
  _ViewModel({
    required this.patients,
    required this.loaded,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  factory _ViewModel.fromStore(Store<AppState> store) {
    final dispensing = store.state.dispensingState;
    final orders = store.state.pharmacyOrdersState;
    return _ViewModel(
      patients: pharmacyPatients(store.state),
      // Scripts and orders both name patients; either is enough to start.
      loaded: dispensing.hasLoadedOnce || orders.hasLoadedOnce,
      loading: dispensing.isLoading || orders.isLoading,
      error: dispensing.errorMessage ?? orders.errorMessage,
      onRefresh: () {
        store.dispatch(const LoadDispensingQueueAction());
        store.dispatch(const LoadPharmacyOrdersAction());
      },
    );
  }

  final List<PharmacyPatient> patients;
  final bool loaded;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;
}
