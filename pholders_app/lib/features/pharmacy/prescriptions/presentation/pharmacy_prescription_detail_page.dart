import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../shared/utils/responsive_helper.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../dispensing_queue/data/models/claimed_prescription.dart';
import '../../dispensing_queue/redux/dispensing_actions.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/redux/orders_actions.dart';
import '../data/pharmacy_script.dart';
import 'pharmacy_prescriptions_page.dart' show dayMonth;
import 'script_widgets.dart';
import '../../../../shared/widgets/logo_loader.dart';

/// One claimed script: who it is for, what to give them, how they pay and
/// whether they collect or want it delivered, and the step it is at.
///
/// Marking it dispensed here is the "processed" step. Accepting the order
/// and marking it ready happen on the order, which this page links to.
///
/// It is not a page of its own: Prescriptions shows it in place of its
/// table when a script is opened, with the script's steps on its track.
class PharmacyPrescriptionDetailPage extends StatelessWidget {
  const PharmacyPrescriptionDetailPage({
    super.key,
    required this.prescriptionId,
  });

  final String prescriptionId;

  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(prescriptionId);
    return StoreConnector<AppState, _DetailViewModel>(
      distinct: true,
      converter: (store) => _DetailViewModel.fromStore(store, id),
      onInit: (store) {
        // Opened from a link or a refresh, nothing is in the store yet.
        if (!store.state.dispensingState.hasLoadedOnce) {
          store.dispatch(const LoadDispensingQueueAction());
        }
        if (!store.state.pharmacyOrdersState.hasLoadedOnce) {
          store.dispatch(const LoadPharmacyOrdersAction());
        }
      },
      // Laid out as an order's details are: the way back and the patient's
      // name are in the Prescriptions heading; only the details scroll.
      builder: (context, vm) => _body(context, vm),
    );
  }

  Widget _body(BuildContext context, _DetailViewModel vm) {
    final row = vm.row;
    if (row == null) {
      if (!vm.loaded) {
        return vm.error != null
            ? Align(
                alignment: Alignment.topLeft,
                child: _notice(vm.error!, retry: vm.onRefresh))
            : const Center(child: LogoLoader());
      }
      return Align(
        alignment: Alignment.topLeft,
        child: _notice(
            'This script is not among the ones claimed for this pharmacy.'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (row.stage == ScriptStage.closed) ...[
          _closedNotice(row),
          const SizedBox(height: 12),
        ],
        Expanded(child: _detailCard(context, row, vm)),
      ],
    );
  }

  /// A closed script says what happened to its order. Its steps are on
  /// the Prescriptions track.
  Widget _closedNotice(PharmacyScript row) {
    return Container(
      key: const ValueKey('script-closed'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'The order for this script was '
        '${row.order?.status.label.toLowerCase() ?? 'closed'}.',
        style: const TextStyle(fontSize: 13, color: Color(0xFF991B1B)),
      ),
    );
  }

  /// The white card with the teal edge. It fills the space it is given and
  /// the details scroll inside it; each section shows only when the script
  /// has something for it.
  Widget _detailCard(
      BuildContext context, PharmacyScript row, _DetailViewModel vm) {
    final pad = ResponsiveHelper.isMobile(context) ? 14.0 : 24.0;
    final script = row.script;
    final order = row.order;
    final claimed = script.claimedAt?.toLocal();
    final dispensedAt = script.dispensedAt?.toLocal();
    final lastUpdate = row.lastUpdateSent;
    final patient = [
      ('Name', script.patientName),
      ('Email', script.patientEmail ?? ''),
      ('Phone', script.patientPhone ?? ''),
    ].where((field) => field.$2.trim().isNotEmpty).toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(left: BorderSide(color: scriptAqua, width: 11)),
        ),
        child: SingleChildScrollView(
          key: const ValueKey('script-details-scroll'),
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // What the script is and where it stands.
              Wrap(
                spacing: 16,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (claimed != null)
                    Text('Claimed ${dayMonth(claimed)}',
                        style: const TextStyle(
                            fontSize: 12, color: scriptTextMuted)),
                  if (dispensedAt != null)
                    Text('Dispensed ${dayMonth(dispensedAt)}',
                        style: const TextStyle(
                            fontSize: 12, color: scriptTextMuted)),
                  StageBadge(stage: row.stage),
                  if (lastUpdate != null)
                    Row(
                      key: const ValueKey('patient-notified'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PatientNotifiedBell(lastUpdate: lastUpdate),
                        const SizedBox(width: 6),
                        Text(
                          'Patient notified: $lastUpdate',
                          style: const TextStyle(
                              fontSize: 12, color: scriptTextMuted),
                        ),
                      ],
                    ),
                ],
              ),
              for (final section in <Widget?>[
                _section('Prescription', [
                  _field('Script', script.number, key: 'script-number'),
                  if (script.diagnosis != null)
                    _field('Diagnosis', script.diagnosis!),
                ]),
                if (patient.isNotEmpty)
                  _section('Patient Information', [
                    for (final (label, value) in patient) _field(label, value),
                  ]),
                _section('Prescription Actions', [_actions(context, row, vm)]),
                if (script.medicines.isNotEmpty) _medicines(script),
                if (order != null)
                  _section('Collection and Payment', [
                    _field('Payment',
                        order.isMedicalAid ? 'Medical aid' : 'Self-pay'),
                    _field('Getting it',
                        order.isDelivery ? 'Delivery' : 'Collect in store'),
                    _field('Order', '${order.reference} · ${order.status.label}'),
                    _field('Patient pays', order.dueLabel),
                  ]),
              ].whereType<Widget>()) ...[
                const SizedBox(height: 24),
                section,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _medicines(ClaimedPrescription script) {
    return _section('Medicines', [
      Container(
        decoration: BoxDecoration(
          color: _fieldBg,
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final medicine in script.medicines)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.medication_outlined,
                          size: 18, color: scriptTeal),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            medicine.name,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: scriptTextDark,
                            ),
                          ),
                          if (medicine.detail.isNotEmpty)
                            Text(medicine.detail,
                                style: const TextStyle(
                                    fontSize: 12, color: scriptTextMuted)),
                          if ((medicine.instructions ?? '').trim().isNotEmpty)
                            Text(medicine.instructions!,
                                style: const TextStyle(
                                    fontSize: 12, color: scriptTextMuted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ]);
  }

  Widget _actions(BuildContext context, PharmacyScript row, _DetailViewModel vm) {
    final order = row.order;
    final busy = vm.busy && !row.dispensed;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (row.dispensed)
          const Row(
            key: ValueKey('script-dispensed'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, size: 18, color: Color(0xFF16A34A)),
              SizedBox(width: 6),
              Text('Dispensed',
                  style: TextStyle(fontSize: 14, color: Color(0xFF16A34A))),
            ],
          )
        else
          FilledButton.icon(
            key: const ValueKey('script-dispense'),
            style: FilledButton.styleFrom(backgroundColor: scriptTeal),
            onPressed: busy ? null : () => _confirmDispense(context, row, vm),
            icon: const Icon(Icons.done_all, size: 18),
            label: Text(busy ? 'Working…' : 'Mark as dispensed'),
          ),
        if (order != null)
          OutlinedButton(
            key: const ValueKey('script-open-order'),
            onPressed: () => context.go(AppRoutes.pharmacyOrderDetail
                .replaceFirst(':orderId', '${order.id}')),
            child: Text(_orderActionLabel(order)),
          ),
        if (vm.dispenseError != null)
          Text(
            vm.dispenseError!,
            key: const ValueKey('script-error'),
            style: const TextStyle(fontSize: 13, color: Color(0xFFDC2626)),
          ),
      ],
    );
  }

  String _orderActionLabel(PharmacyOrder order) => switch (order.status) {
        OrderStatus.pending => 'Accept or reject the order',
        OrderStatus.accepted ||
        OrderStatus.claimApproved ||
        OrderStatus.preparing =>
          'Update the order',
        _ => 'Open the order',
      };

  /// Confirms a dispense once it is saved. A failure is already shown on the
  /// page, from the queue's error.
  Future<void> _dispense(
      BuildContext context, PharmacyScript row, _DetailViewModel vm) async {
    try {
      await vm.onDispense(row.id);
    } catch (_) {
      return;
    }
    if (!context.mounted) return;
    AppFeedback.success(context,
        '${row.script.number} dispensed to ${row.script.patientName}.');
  }

  void _confirmDispense(
      BuildContext context, PharmacyScript row, _DetailViewModel vm) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mark this script as dispensed?'),
        content: Text(
          'Confirm ${row.script.patientName} has been given '
          '${row.script.medicineSummary}. The prescribing doctor is told it '
          'was dispensed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('script-dispense-confirm'),
            style: FilledButton.styleFrom(backgroundColor: scriptTeal),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _dispense(context, row, vm);
            },
            child: const Text('Dispensed'),
          ),
        ],
      ),
    );
  }

  /// A section as an order's page has them: a bold title, then its rows.
  Widget _section(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: scriptTextDark,
          ),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    );
  }

  /// A label and its value in a pale field, as on an order's page.
  Widget _field(String label, String value, {String? key}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            SizedBox(
              width: 100,
              child: Text(label,
                  style:
                      const TextStyle(fontSize: 13, color: scriptTextMuted)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _fieldBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  value,
                  key: key == null ? null : ValueKey(key),
                  style:
                      const TextStyle(fontSize: 13, color: scriptTextDark),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _notice(String text, {VoidCallback? retry}) => ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(left: BorderSide(color: scriptAqua, width: 11)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text,
                  style:
                      const TextStyle(fontSize: 14, color: scriptTextMuted)),
              if (retry != null)
                TextButton(onPressed: retry, child: const Text('Try again')),
            ],
          ),
        ),
      );
}

const Color _fieldBg = Color(0xFFE8F8F8);

class _DetailViewModel {
  _DetailViewModel({
    required this.row,
    required this.loaded,
    required this.busy,
    required this.error,
    required this.dispenseError,
    required this.onRefresh,
    required this.onDispense,
  });

  factory _DetailViewModel.fromStore(Store<AppState> store, int? id) {
    final dispensing = store.state.dispensingState;
    PharmacyScript? row;
    if (id != null) {
      for (final candidate in pharmacyScripts(store.state)) {
        if (candidate.id == id) row = candidate;
      }
    }
    return _DetailViewModel(
      row: row,
      loaded: dispensing.hasLoadedOnce,
      busy: id != null && dispensing.busyIds.contains(id),
      error: dispensing.errorMessage,
      // A failed dispense leaves the error on the slice; show it here only
      // while the script is still waiting, which it then still is.
      dispenseError: row != null && !row.dispensed ? dispensing.errorMessage : null,
      onRefresh: () {
        store.dispatch(const LoadDispensingQueueAction());
        store.dispatch(const LoadPharmacyOrdersAction());
      },
      onDispense: (prescriptionId) {
        final done = Completer<void>();
        store.dispatch(DispensePrescriptionAction(
            prescriptionId: prescriptionId, result: done));
        return done.future;
      },
    );
  }

  final PharmacyScript? row;
  final bool loaded;
  final bool busy;
  final String? error;
  final String? dispenseError;
  final VoidCallback onRefresh;
  final Future<void> Function(int prescriptionId) onDispense;

  @override
  bool operator ==(Object other) =>
      other is _DetailViewModel &&
      other.row?.id == row?.id &&
      other.row?.stage == row?.stage &&
      other.row?.patientNotified == row?.patientNotified &&
      identical(other.row?.script, row?.script) &&
      identical(other.row?.order, row?.order) &&
      other.loaded == loaded &&
      other.busy == busy &&
      other.error == error &&
      other.dispenseError == dispenseError;

  @override
  int get hashCode =>
      Object.hash(row?.id, row?.stage, loaded, busy, error, dispenseError);
}
