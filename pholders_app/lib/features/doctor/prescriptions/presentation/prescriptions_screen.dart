import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:redux/redux.dart';

import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/shared/widgets/app_feedback.dart';
import 'package:pholders_app/shared/utils/dialogs.dart';
import 'package:pholders_app/shared/utils/responsive_helper.dart';
import 'package:pholders_app/features/doctor/patients/presentation/patients_screen.dart'
    show Patient;
import 'package:pholders_app/features/doctor/prescriptions/data/models/prescription.dart'
    as api;
import 'package:pholders_app/features/doctor/prescriptions/data/models/signing_receipt.dart';
import 'package:pholders_app/features/doctor/prescriptions/presentation/interaction_check_dialog.dart';
import 'package:pholders_app/features/doctor/prescriptions/presentation/signing_receipt_dialog.dart';
import 'package:pholders_app/features/doctor/prescriptions/presentation/new_prescription_dialog.dart';
import 'package:pholders_app/features/doctor/prescriptions/redux/prescriptions_actions.dart';
import 'package:pholders_app/features/doctor/prescriptions/presentation/prescription_details_screen.dart';
import '../../../../shared/widgets/logo_loader.dart';
import '../../../../shared/widgets/progress_track.dart';

// ─── Colors ───────────────────────────────────────────────────────────────────
class RxColors {
  static const teal = Color(0xFF2EC4C4);
  static const tealLight = Color(0xFFE6F7F7);
  static const bg = Color(0xFFF4FAFA);
  static const textPrimary = Color(0xFF1A2B2B);
  static const textSecondary = Color(0xFF8A9E9E);
  static const border = Color(0xFFE8F0F0);
  static const cardBg = Color(0xFFFFFFFF);
  static const approvedBg = Color(0xFFD9F3F3);
  static const approvedText = Color(0xFF2EC4C4);
  static const pendingBg = Color(0xFFFFF3DC);
  static const pendingText = Color(0xFFF5A623);
  static const dispensedBg = Color(0xFFE8F5E9);
  static const dispensedText = Color(0xFF4CAF50);
  static const expiredBg = Color(0xFFFFEEEE);
  static const expiredText = Color(0xFFFF6B6B);
  static const amber = Color(0xFFF5A623);
}

// ─── Data model ───────────────────────────────────────────────────────────────
enum RxStatus { approved, pending, dispensed, expired, revoked }

class Prescription {
  const Prescription({
    required this.id,
    required this.patientName,
    required this.medication,
    required this.dosage,
    required this.dateIssued,
    required this.status,
    this.note,
    this.issuedOn,
  });
  final String id;
  final String patientName;
  final String medication;
  final String dosage;
  final String dateIssued;
  final RxStatus status;

  /// Read-only detail behind the status: which pharmacy dispensed it and
  /// when, or why it was revoked. The doctor never sets either.
  final String? note;

  /// When it was written, for the details' full date ("22 Oct 2026").
  final DateTime? issuedOn;
}

/// Whether [p] matches what the doctor typed: every word must appear in the
/// patient's name, the diagnosis or the prescription reference.
bool prescriptionMatches(Prescription p, String query) {
  final haystack = '${p.patientName} ${p.medication} ${p.dosage}'.toLowerCase();
  return query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .every(haystack.contains);
}

// ─── Steps ──────────────────────────────────────────────────────────────────

/// What the table shows in its last column, by the step it is on.
enum _RxExtra { status, none, dispensed, reason }

/// A step on the Prescriptions track: a status, or All.
class _RxStep {
  const _RxStep(this.id, this.label, this.colour, this.status, this.extra,
      this.empty,
      {this.apart = false});
  final String id;
  final String label;
  final Color colour;

  /// Null for All.
  final RxStatus? status;
  final _RxExtra extra;

  /// What will appear at this step, and how, while nothing has.
  final String empty;

  /// Expired and Revoked end a prescription anywhere; they are not steps
  /// on the way.
  final bool apart;
}

/// The colour of each status, as its pill shows it.
Color rxStatusColour(RxStatus status) => switch (status) {
      RxStatus.approved => const Color(0xFF6DD0D8),
      RxStatus.pending => const Color(0xFFF2B648),
      RxStatus.dispensed => const Color(0xFF5DBB7B),
      RxStatus.revoked => const Color(0xFFEE8A8A),
      RxStatus.expired => const Color(0xFFEE8A8A),
    };

final _rxSteps = [
  const _RxStep('all', 'All', ProgressTrack.allColour, null, _RxExtra.status,
      'Prescriptions you write appear here. Use New Prescription to write '
      'one.'),
  _RxStep('pending', 'Pending', rxStatusColour(RxStatus.pending),
      RxStatus.pending, _RxExtra.none,
      'Prescriptions you have written but not yet signed wait here. Sign one '
      'to send it to the patient.'),
  _RxStep('approved', 'Approved', rxStatusColour(RxStatus.approved),
      RxStatus.approved, _RxExtra.none,
      'Signed prescriptions wait here until a pharmacy dispenses them.'),
  _RxStep('dispensed', 'Dispensed', rxStatusColour(RxStatus.dispensed),
      RxStatus.dispensed, _RxExtra.dispensed,
      'Prescriptions appear here once a pharmacy has dispensed them.'),
  _RxStep('expired', 'Expired', rxStatusColour(RxStatus.expired),
      RxStatus.expired, _RxExtra.none,
      'Signed prescriptions that ran out before a pharmacy dispensed them '
      'appear here.',
      apart: true),
  _RxStep('revoked', 'Revoked', rxStatusColour(RxStatus.revoked),
      RxStatus.revoked, _RxExtra.reason,
      'Prescriptions you revoke appear here, with the reason you gave.',
      apart: true),
];

/// Below this width the track runs across the top instead of down the left.
const double _sideTrackWidth = 760;

// ─── Prescriptions Screen ─────────────────────────────────────────────────────
class PrescriptionsScreen extends StatefulWidget {
  const PrescriptionsScreen({super.key, this.patient});
  final Patient? patient;

  @override
  State<PrescriptionsScreen> createState() => _PrescriptionsScreenState();
}

class _PrescriptionsScreenState extends State<PrescriptionsScreen> {
  String _stepId = 'all';

  _RxStep get _step => _rxSteps.firstWhere((step) => step.id == _stepId);

  final _searchController = TextEditingController();
  String _query = '';

  /// The table's rows, which scroll under a fixed header.
  final _rowsScroll = ScrollController();

  @override
  void dispose() {
    _searchController.dispose();
    _rowsScroll.dispose();
    super.dispose();
  }

  Prescription? _selectedPrescription; // null = list, non-null = details

  /// Opened from a patient's profile, only that patient's prescriptions are
  /// shown, filtered from the doctor's own list (the backend has no
  /// per-patient list for doctors). It used to show eight invented
  /// Isotretinoin scripts under the real patient's name.
  int? get _patientId =>
      widget.patient == null ? null : int.tryParse(widget.patient!.id);

  /// Rows from the API, refreshed by the store.
  List<Prescription> _livePrescriptions = const [];

  List<Prescription> get _source => _livePrescriptions;

  /// Opens the real create form. The list refreshes itself on success, so
  /// nothing needs adding to local state here.
  Future<void> _newPrescription() async {
    await showDialog<bool>(
      context: context,
      builder: (_) => const NewPrescriptionDialog(),
    );
  }

  /// Runs the drug interaction check and shows the report.
  ///
  /// Most useful before signing: a signed prescription cannot be edited, so
  /// anything flagged afterwards can only be revoked.
  void _checkInteractions(Prescription rx) {
    showDialog<void>(
      context: context,
      builder: (_) => InteractionCheckDialog(
        prescriptionId: int.parse(rx.id),
        patientName: rx.patientName,
      ),
    );
  }

  /// The prescription whose receipt has already been shown, so a rebuild
  /// cannot reopen the dialog over itself.
  int? _receiptShownFor;

  /// Shows the QR and access link as soon as signing returns them.
  ///
  /// It has to be automatic: the token exists only in the sign response, so
  /// there is no screen the doctor could navigate back to for it.
  void _maybeShowReceipt(SigningReceipt? receipt) {
    if (receipt == null || _receiptShownFor == receipt.prescriptionId) return;
    _receiptShownFor = receipt.prescriptionId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => SigningReceiptDialog(receipt: receipt),
      );
    });
  }

  /// Signs a prescription after confirming, since signing is what makes it
  /// legally valid and dispensable.
  Future<void> _signPrescription(Prescription rx) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign this prescription?'),
        content: Text(
          'Signing ${rx.dosage} for ${rx.patientName} makes it valid and '
          'dispensable by a pharmacy. It cannot be edited afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = Completer<RxActionOutcome>();
    StoreProvider.of<AppState>(context).dispatch(SignPrescriptionAction(
        prescriptionId: int.parse(rx.id), result: result));
    try {
      final outcome = await result.future;
      if (!mounted) return;
      // With a QR code the receipt dialog is the confirmation; a toast
      // behind it would only be hidden.
      if (outcome.hasReceipt) return;
      final ref = outcome.number ?? rx.dosage;
      AppFeedback.success(
        context,
        outcome.serverErrorAfterSave
            ? 'Prescription $ref is signed, but the patient may not have been '
                'notified by email.'
            : 'Prescription $ref is signed and valid for dispensing. No QR '
                'code was returned for it.',
      );
    } catch (e) {
      if (!mounted) return;
      AppFeedback.error(
        context,
        e,
        title: 'Prescription not signed',
        onRetry: () => _signPrescription(rx),
      );
    }
  }

  /// Revokes a signed prescription so it can no longer be dispensed.
  ///
  /// A reason is required, not optional politeness: the backend rejects a
  /// revoke without one, and it is what the record keeps in place of a delete.
  Future<void> _revokePrescription(Prescription rx) async {
    final controller = TextEditingController();
    final reason = await showDialogThenDispose<String>(
      context: context,
      controllers: [controller],
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final text = controller.text.trim();
          return AlertDialog(
            title: const Text('Revoke this prescription?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${rx.dosage} for ${rx.patientName} will no longer be '
                  'dispensable. This cannot be undone.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'e.g. Prescribed in error',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: RxColors.expiredText),
                onPressed: text.isEmpty ? null : () => Navigator.pop(ctx, text),
                child: const Text('Revoke'),
              ),
            ],
          );
        },
      ),
    );
    if (reason == null || !mounted) return;
    final result = Completer<RxActionOutcome>();
    StoreProvider.of<AppState>(context).dispatch(
      RevokePrescriptionAction(
        prescriptionId: int.parse(rx.id),
        reason: reason,
        result: result,
      ),
    );
    try {
      final outcome = await result.future;
      if (!mounted) return;
      final ref = outcome.number ?? rx.dosage;
      AppFeedback.success(
        context,
        outcome.serverErrorAfterSave
            ? 'Prescription $ref is revoked and can no longer be dispensed, '
                'but the patient may not have been notified by email.'
            : 'Prescription $ref is revoked and can no longer be dispensed.',
      );
    } catch (e) {
      if (!mounted) return;
      AppFeedback.error(context, e, title: 'Prescription not revoked');
    }
  }

  /// Maps an API prescription onto the row model this screen renders.
  ///
  /// `GET /prescriptions/doctor/all` carries no medicines, so the medication
  /// and dosage columns hold the diagnosis and the reference number instead —
  /// the headers change to match when live.
  static Prescription _fromApi(api.Prescription p) {
    return Prescription(
      id: p.id.toString(),
      patientName: p.patientName,
      medication: p.diagnosis ?? '-',
      dosage: p.number,
      dateIssued: p.formattedDate,
      issuedOn: p.createdAt,
      // Dispensing is tracked separately from the signature, so a dispensed
      // script still reads as 'signed'. A revoke outranks it: a withdrawn
      // script should not look fulfilled.
      status: switch (p.status) {
        api.PrescriptionStatus.revoked => RxStatus.revoked,
        api.PrescriptionStatus.signed =>
          p.isDispensed ? RxStatus.dispensed : RxStatus.approved,
        api.PrescriptionStatus.pending => RxStatus.pending,
        api.PrescriptionStatus.unknown => RxStatus.pending,
      },
      note: p.dispensedSummary ??
          (p.revokeReason == null ? null : 'Revoked: ${p.revokeReason}'),
    );
  }

  @override
  void initState() {
    super.initState();
    // The list is loaded once, at sign-in, and refreshes itself after a
    // prescription is written, signed or revoked. Opening the tab only
    // asks for it if that first load has not happened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final store = StoreProvider.of<AppState>(context);
      final state = store.state.prescriptionsState;
      if (!state.hasLoadedOnce && !state.isLoading) {
        store.dispatch(const LoadPrescriptionsAction());
      }
    });
  }

  List<Prescription> get _filtered {
    final status = _step.status;
    return _source
        .where((p) => status == null || p.status == status)
        .where((p) => prescriptionMatches(p, _query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    // Sample-data mode renders straight from local state.
    // Live mode feeds the rows from the store, keeping the same layout.
    return StoreConnector<AppState, _RxViewModel>(
      converter: _RxViewModel.fromStore,
      builder: (context, vm) {
        final patientId = _patientId;
        _livePrescriptions = vm.prescriptions
            .where((p) => patientId == null || p.patientId == patientId)
            .map(_fromApi)
            .toList();
        // Checked on every build rather than via onDidChange: the receipt
        // must not be missed, and the guard inside makes repeats harmless.
        _maybeShowReceipt(vm.signingReceipt);

        if (vm.isLoading && !vm.hasLoadedOnce) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(48),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LogoLoader(),
                  SizedBox(height: 16),
                  // The API sleeps when idle, so a first load can take ~30s.
                  Text('Loading prescriptions...',
                      style: TextStyle(color: RxColors.textSecondary)),
                ],
              ),
            ),
          );
        }

        if (vm.errorMessage != null && vm.prescriptions.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(48),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined,
                      size: 40, color: RxColors.textSecondary),
                  const SizedBox(height: 12),
                  Text(vm.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: RxColors.textSecondary)),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () => StoreProvider.of<AppState>(context)
                        .dispatch(const LoadPrescriptionsAction()),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          );
        }

        return _buildContent(context);
      },
    );
  }

  /// The steps, each with how many are at it; picking one opens them.
  Widget _buildListTrack({required bool across}) {
    return ProgressTrack(
      keyPrefix: 'rxs',
      across: across,
      selected: _stepId,
      onSelect: (id) => setState(() => _stepId = id),
      steps: [
        for (final step in _rxSteps)
          TrackStep(
            id: step.id,
            label: step.label,
            colour: step.colour,
            apart: step.apart,
            count: step.status == null
                ? _source.length
                : _source.where((p) => p.status == step.status).length,
          ),
      ],
    );
  }

  /// One prescription's own steps: written, signed, dispensed, with those
  /// it has passed ticked. An expired or revoked one ends on that, apart.
  Widget _buildItemTrack(Prescription rx, {required bool across}) {
    const flow = [RxStatus.pending, RxStatus.approved, RxStatus.dispensed];
    final ended =
        rx.status == RxStatus.expired || rx.status == RxStatus.revoked;
    // Expired and revoked prescriptions were signed first.
    final at = ended ? flow.length - 1 : flow.indexOf(rx.status);
    return ProgressTrack(
      keyPrefix: 'rx',
      across: across,
      title: 'Prescription progress',
      selected: rx.status.name,
      onSelect: null,
      steps: [
        for (var i = 0; i < flow.length; i++)
          TrackStep(
            id: flow[i].name,
            label: _rxSteps.firstWhere((s) => s.status == flow[i]).label,
            colour: rxStatusColour(flow[i]),
            done: i < at,
          ),
        if (ended)
          TrackStep(
            id: rx.status.name,
            label: _rxSteps.firstWhere((s) => s.status == rx.status).label,
            colour: rxStatusColour(rx.status),
            apart: true,
          ),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    // Show details screen when a prescription is selected
    if (_selectedPrescription != null) {
      final open = _selectedPrescription!;
      // The list's own row, so a sign or revoke made meanwhile shows.
      final rx = _source.firstWhere((p) => p.id == open.id,
          orElse: () => open);
      final details = LayoutBuilder(
        builder: (context, c) {
          final side = widget.patient == null &&
              c.maxWidth >= _sideTrackWidth &&
              !ResponsiveHelper.isMobile(context);
          return PrescriptionDetailsScreen(
            prescription: rx,
            onBack: () => setState(() => _selectedPrescription = null),
            track: _buildItemTrack(rx, across: !side),
            trackAside: side,
          );
        },
      );
      if (widget.patient != null) return details;
      // On its own page, on the same pale panel as the list, so opening one
      // changes what is on the panel and not the page around it.
      return LayoutBuilder(builder: (context, c) {
        final compact = ResponsiveHelper.isMobile(context);
        final panel = Container(
          padding: ResponsiveHelper.panelPadding(context),
          decoration: BoxDecoration(
            color: const Color(0xFFE3F5F6),
            borderRadius: BorderRadius.circular(compact ? 20 : 32),
          ),
          child: details,
        );
        return Material(
          color: Colors.white,
          child: Padding(
            padding: ResponsiveHelper.pageMargin(context),
            child: c.hasBoundedHeight ? panel : Align(child: panel),
          ),
        );
      });
    }

    Widget row(Prescription rx) => _RxRow(
          prescription: rx,
          extra: _step.extra,
          onViewDetails: () => setState(() => _selectedPrescription = rx),
          onSign: rx.status == RxStatus.pending
              ? () => _signPrescription(rx)
              : null,
          onRevoke: rx.status == RxStatus.approved
              ? () => _revokePrescription(rx)
              : null,
          onCheckInteractions: () => _checkInteractions(rx),
        );

    return LayoutBuilder(builder: (context, c) {
      // Given a height, the card fills it and only the rows scroll, under
      // the header, filters and column labels. Too short a space, or none
      // given, and the whole card scrolls instead.
      // A phone always scrolls the whole card: the header alone fills most
      // of its screen.
      final compact = ResponsiveHelper.isMobile(context);
      final fill = !compact && c.hasBoundedHeight && c.maxHeight >= 420;
      final rows = _filtered;

      final standalone = widget.patient == null;

      // ── Header ──────────────────────────────────────────────────────────
      // On its own page the title sits on the pale panel, large, as in the
      // design. Inside a patient's profile it stays the small card heading.
      final header = standalone
          ? Row(
              children: [
                Expanded(
                  child: Text(
                    'Prescriptions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: compact ? 24 : 30, color: Colors.black),
                  ),
                ),
                const SizedBox(width: 12),
                _NewPrescriptionButton(onTap: _newPrescription, solid: true),
              ],
            )
          : Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: RxColors.tealLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.medication,
                      color: RxColors.textPrimary, size: 20),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text(
                    'Prescriptions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, color: RxColors.textPrimary),
                  ),
                ),
                _NewPrescriptionButton(onTap: _newPrescription),
              ],
            );

      final subtitle = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              'Create, review, and manage patient prescriptions',
              style: TextStyle(
                  fontSize: standalone && !compact ? 18 : 15,
                  color: const Color(0xFF7C8B8D)),
            ),
          ),
          if (standalone)
            Text(
              'Total: ${_source.length}',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF4A5A5C)),
            ),
        ],
      );

      final search = SizedBox(
            width: compact ? double.infinity : 280,
            height: 36,
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _searchController,
              builder: (context, value, _) => TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search patient, diagnosis or reference',
                  hintStyle: const TextStyle(
                      fontSize: 12, color: RxColors.textSecondary),
                  prefixIcon: const Icon(Icons.search,
                      size: 18, color: RxColors.textPrimary),
                  suffixIcon: value.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                  filled: true,
                  // White on the pale panel, pale inside the white card.
                  fillColor: standalone ? Colors.white : RxColors.tealLight,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          );
      // The steps are on the track now; the search sits on its own, at
      // the right, or full width on a phone.
      final filters = compact
          ? search
          : Align(alignment: Alignment.centerRight, child: search);
      final step = _step;
      // Down the left when there is room and the rows have a height;
      // otherwise across the top.
      final side = standalone && fill && c.maxWidth >= _sideTrackWidth;

      // ── Table header ────────────────────────────────────────────────────
      // Standalone, the labels sit on the panel above the card, so they are
      // inset by the card's teal edge and padding to line up with the rows.
      final tableHeader = Container(
        padding: standalone
            ? const EdgeInsets.fromLTRB(40, 0, 44, 8)
            : const EdgeInsets.fromLTRB(8, 0, 8, 8),
        decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(
                  color: standalone ? const Color(0xFFD3E6E7) : RxColors.border,
                  width: 2)),
        ),
        child: Row(
          children: [
            const Expanded(
                flex: _patientFlex, child: _RxHeaderCell('Patient')),
            // The list carries no medicines, so the diagnosis and the
            // reference stand where the design has medication and dosage.
            const Expanded(
                flex: _diagnosisFlex, child: _RxHeaderCell('Diagnosis')),
            const Expanded(
                flex: _referenceFlex, child: _RxHeaderCell('Reference')),
            const Expanded(
                flex: _dateFlex, child: _RxHeaderCell('Date Issued')),
            if (step.extra != _RxExtra.none)
              Expanded(
                flex: _statusFlex,
                child: _RxHeaderCell(switch (step.extra) {
                  _RxExtra.dispensed => 'Dispensed',
                  _RxExtra.reason => 'Reason',
                  _ => 'Status',
                }),
              ),
            const SizedBox(
                width: _actionsWidth,
                child: Center(child: _RxHeaderCell('Actions'))),
          ],
        ),
      );

      // ── Table rows ──────────────────────────────────────────────────────
      final Widget rowsArea;
      if (rows.isEmpty) {
        rowsArea = Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
                _query.trim().isEmpty
                    ? step.empty
                    : 'No prescriptions match "${_query.trim()}"',
                key: ValueKey('rxs-empty-${step.id}'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13, color: RxColors.textSecondary)),
          ),
        );
      } else if (fill) {
        rowsArea = Scrollbar(
          controller: _rowsScroll,
          thumbVisibility: true,
          child: ListView.builder(
            controller: _rowsScroll,
            padding: const EdgeInsets.only(right: 12),
            itemCount: rows.length,
            itemBuilder: (_, i) => row(rows[i]),
          ),
        );
      } else {
        rowsArea = Column(children: [for (final rx in rows) row(rx)]);
      }

      if (standalone) {
        // As the patients page: the pale panel holds the title, filters and
        // column labels; only the rows sit in the white card on its teal edge.
        final rowsCard = _RxEdgedCard(
          child: rows.isNotEmpty && fill
              ? rowsArea
              : Align(alignment: Alignment.topCenter, child: rowsArea),
        );
        final panel = Container(
          padding: ResponsiveHelper.panelPadding(context),
          decoration: BoxDecoration(
            color: const Color(0xFFE3F5F6),
            borderRadius: BorderRadius.circular(compact ? 20 : 32),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
            children: [
              header,
              const SizedBox(height: 6),
              subtitle,
              const SizedBox(height: 18),
              filters,
              const SizedBox(height: 20),
              if (side)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                          width: 210, child: _buildListTrack(across: false)),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            tableHeader,
                            const SizedBox(height: 14),
                            Expanded(child: rowsCard),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else if (fill) ...[
                _buildListTrack(across: true),
                const SizedBox(height: 12),
                tableHeader,
                const SizedBox(height: 14),
                Expanded(child: rowsCard),
              ] else ...[
                _buildListTrack(across: true),
                const SizedBox(height: 12),
                ResponsiveHelper.tableOnPhone(
                  context,
                  Column(children: [
                    tableHeader,
                    const SizedBox(height: 14),
                    rowsCard,
                  ]),
                ),
              ],
            ],
          ),
        );
        final outer = ResponsiveHelper.pageMargin(context);
        return Material(
          color: Colors.white,
          child: fill
              ? Padding(padding: outer, child: panel)
              : SingleChildScrollView(padding: outer, child: panel),
        );
      }

      final card = _RxEdgedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
          children: [
            header,
            const SizedBox(height: 10),
            subtitle,
            const SizedBox(height: 22),
            filters,
            const SizedBox(height: 14),
            _buildListTrack(across: true),
            const SizedBox(height: 16),
            if (fill && rows.isNotEmpty) ...[
              tableHeader,
              Expanded(child: rowsArea),
            ] else
              ResponsiveHelper.tableOnPhone(
                context,
                Column(children: [tableHeader, rowsArea]),
              ),
          ],
        ),
      );

      // Inside a patient's profile the tab already sits on the pale panel.
      const padding = EdgeInsets.all(4);
      return Material(
        color: Colors.transparent,
        child: fill
            ? Padding(padding: padding, child: card)
            : SingleChildScrollView(padding: padding, child: card),
      );
    });
  }
}

// Column shares of the table.
const _patientFlex = 4;
const _diagnosisFlex = 4;
const _referenceFlex = 3;
const _dateFlex = 3;
const _statusFlex = 3;
const _actionsWidth = 110.0;

/// A white card on the design's teal edge.
class _RxEdgedCard extends StatelessWidget {
  const _RxEdgedCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF6DD0D8),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: child,
      ),
    );
  }
}

/// The pale pill with a teal plus, top right.
class _NewPrescriptionButton extends StatelessWidget {
  const _NewPrescriptionButton({required this.onTap, this.solid = false});
  final VoidCallback onTap;

  /// The page's own button: solid teal, as in the design. Inside a
  /// patient's profile it stays the pale pill.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    if (solid) {
      return InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 22, 8),
          decoration: BoxDecoration(
            color: const Color(0xFF2E9FA5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_box_outlined, size: 22, color: Colors.black),
              SizedBox(width: 12),
              Text('New Prescription',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white)),
            ],
          ),
        ),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(3, 3, 18, 3),
        decoration: BoxDecoration(
          color: RxColors.tealLight,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: Color(0xFF2E9FA5),
              child: Icon(Icons.add, size: 22, color: Colors.black),
            ),
            SizedBox(width: 14),
            Text('New Prescription',
                style: TextStyle(fontSize: 12, color: Color(0xFF2E9FA5))),
          ],
        ),
      ),
    );
  }
}

// ─── Table header cell ────────────────────────────────────────────────────────
class _RxHeaderCell extends StatelessWidget {
  const _RxHeaderCell(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(label,
        style: const TextStyle(fontSize: 12, color: Color(0xFF9AA5A6)));
  }
}

// ─── Prescription row ─────────────────────────────────────────────────────────
class _RxRow extends StatefulWidget {
  const _RxRow({
    required this.prescription,
    required this.onViewDetails,
    this.extra = _RxExtra.status,
    this.onSign,
    this.onRevoke,
    this.onCheckInteractions,
  });
  final Prescription prescription;
  final VoidCallback onViewDetails;

  /// The last column, as the step the table is on asks for.
  final _RxExtra extra;

  /// Null when the action does not apply to this prescription's status.
  final VoidCallback? onSign;
  final VoidCallback? onRevoke;

  /// Null for sample rows, which have no prescription on the server to check.
  final VoidCallback? onCheckInteractions;

  @override
  State<_RxRow> createState() => _RxRowState();
}

class _RxRowState extends State<_RxRow> {
  bool _hovered = false;

  void _showMenu(BuildContext context) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.15),
      builder: (_) => _RxActionsMenu(
        onViewDetails: widget.onViewDetails,
        onSign: widget.onSign,
        onRevoke: widget.onRevoke,
        onCheckInteractions: widget.onCheckInteractions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rx = widget.prescription;
    const cell = TextStyle(fontSize: 12, color: Color(0xFF6C6C6C));
    final initials = rx.patientName
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onViewDetails,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: _hovered
                ? RxColors.tealLight.withValues(alpha: 0.5)
                : Colors.transparent,
            border: const Border(
                bottom: BorderSide(color: Color(0xFFF2F5F5), width: 1.5)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              // Patient: initials on the design's ringed avatar, then name.
              Expanded(
                flex: _patientFlex,
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: RxColors.tealLight,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0xFF2E9FA5), width: 1.5),
                      ),
                      child: Text(initials,
                          style: const TextStyle(
                              color: Color(0xFF2E9FA5),
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 14),
                    Flexible(
                      child: Text(rx.patientName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, color: RxColors.textPrimary)),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: _diagnosisFlex,
                child: Text(rx.medication,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: cell),
              ),
              Expanded(
                flex: _referenceFlex,
                child: Text(rx.dosage,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: cell),
              ),
              Expanded(
                flex: _dateFlex,
                child: Text(rx.dateIssued, style: cell),
              ),
              if (widget.extra == _RxExtra.dispensed)
                Expanded(
                  flex: _statusFlex,
                  child: Text(rx.note ?? 'Dispensed; the pharmacy gave no details',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: cell),
                )
              else if (widget.extra == _RxExtra.reason)
                Expanded(
                  flex: _statusFlex,
                  child: Text(
                      rx.note?.replaceFirst('Revoked: ', '') ??
                          'No reason given',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: cell),
                )
              else if (widget.extra == _RxExtra.status)
              Expanded(
                flex: _statusFlex,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RxStatusBadge(status: rx.status),
                    if (rx.note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          rx.note!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: RxColors.textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
              // Actions: revoke, more.
              //
              // The design also has a pencil and a bin. Neither is offered:
              // a written prescription cannot be edited (the server has no
              // way to, and a signed one is fixed by law), and nothing is
              // ever deleted. Revoking is what the record does instead, so
              // it gets its own icon rather than a bin that implies delete.
              SizedBox(
                width: _actionsWidth,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _RxIconAction(
                      icon: Icons.block,
                      tooltip: widget.onRevoke != null
                          ? 'Revoke prescription'
                          : 'Only a signed prescription not yet dispensed '
                              'can be revoked',
                      onTap: widget.onRevoke,
                    ),
                    _RxIconAction(
                      icon: Icons.more_vert,
                      tooltip: 'More actions',
                      onTap: () => _showMenu(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bare icon in the Actions column; greyed when [onTap] is null.
class _RxIconAction extends StatelessWidget {
  const _RxIconAction({required this.icon, required this.tooltip, this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      iconSize: 18,
      color: RxColors.textPrimary,
      disabledColor: const Color(0xFFC4CCCC),
      icon: Icon(icon),
    );
  }
}

// ─── Status badge ─────────────────────────────────────────────────────────────
/// A solid pill, white text, as in the design.
class _RxStatusBadge extends StatelessWidget {
  const _RxStatusBadge({required this.status});
  final RxStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, label) = switch (status) {
      RxStatus.approved => (const Color(0xFF6DD0D8), 'Approved'),
      RxStatus.pending => (const Color(0xFFF2B648), 'Pending'),
      RxStatus.dispensed => (const Color(0xFF5DBB7B), 'Dispensed'),
      RxStatus.revoked => (const Color(0xFFEE8A8A), 'Revoked'),
      RxStatus.expired => (const Color(0xFFEE8A8A), 'Expired'),
    };
    return Container(
      width: 90,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
    );
  }
}

// ─── Actions menu ─────────────────────────────────────────────────────────────
class _RxActionsMenu extends StatelessWidget {
  const _RxActionsMenu({
    required this.onViewDetails,
    this.onSign,
    this.onRevoke,
    this.onCheckInteractions,
  });
  final VoidCallback onViewDetails;
  final VoidCallback? onSign;
  final VoidCallback? onRevoke;
  final VoidCallback? onCheckInteractions;

  @override
  Widget build(BuildContext context) {
    final actions = [
      _RxAction(
          label: 'View Details',
          icon: Icons.visibility_outlined,
          onTap: () {
            Navigator.pop(context);
            onViewDetails();
          }),
      if (onCheckInteractions != null)
        _RxAction(
            label: 'Check Interactions',
            icon: Icons.science_outlined,
            onTap: () {
              Navigator.pop(context);
              onCheckInteractions!();
            }),
      // Only offered while the prescription is still unsigned.
      if (onSign != null)
        _RxAction(
            label: 'Sign Prescription',
            icon: Icons.draw_outlined,
            onTap: () {
              Navigator.pop(context);
              onSign!();
            }),
      // Only offered once it is signed and therefore dispensable.
      if (onRevoke != null)
        _RxAction(
            label: 'Revoke Prescription',
            icon: Icons.block_outlined,
            onTap: () {
              Navigator.pop(context);
              onRevoke!();
            }),
    ];

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Align(
        alignment: Alignment.center,
        child: Container(
          width: 270,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Close button
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10, right: 10),
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: RxColors.textPrimary, width: 1.5),
                      ),
                      child: const Icon(Icons.close_rounded,
                          size: 14, color: RxColors.textPrimary),
                    ),
                  ),
                ),
              ),
              ...List.generate(actions.length, (i) {
                final isLast = i == actions.length - 1;
                return Column(
                  children: [
                    _RxActionMenuItem(
                      label: actions[i].label,
                      icon: actions[i].icon,
                      onTap: actions[i].onTap,
                      isDanger: actions[i].label == 'Delete',
                    ),
                    if (!isLast)
                      const Divider(
                          height: 1,
                          color: RxColors.border,
                          indent: 16,
                          endIndent: 16),
                  ],
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _RxAction {
  const _RxAction(
      {required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _RxActionMenuItem extends StatefulWidget {
  const _RxActionMenuItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isDanger = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isDanger;

  @override
  State<_RxActionMenuItem> createState() => _RxActionMenuItemState();
}

class _RxActionMenuItemState extends State<_RxActionMenuItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.isDanger
        ? Colors.red.shade400
        : _hovered
            ? RxColors.teal
            : RxColors.textPrimary;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          color: _hovered
              ? (widget.isDanger ? Colors.red.shade50 : RxColors.tealLight)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Icon(widget.icon, size: 17, color: color),
              const SizedBox(width: 12),
              Text(widget.label,
                  style: TextStyle(
                      fontSize: 14,
                      color: color,
                      fontWeight:
                          _hovered ? FontWeight.w500 : FontWeight.w400)),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Store bindings ---------------------------------------------------------

class _RxViewModel {
  const _RxViewModel({
    required this.prescriptions,
    required this.isLoading,
    required this.hasLoadedOnce,
    this.errorMessage,
    this.signingReceipt,
  });

  factory _RxViewModel.fromStore(Store<AppState> store) {
    final state = store.state.prescriptionsState;
    return _RxViewModel(
      prescriptions: state.prescriptions,
      isLoading: state.isLoading,
      hasLoadedOnce: state.hasLoadedOnce,
      errorMessage: state.errorMessage,
      signingReceipt: state.signingReceipt,
    );
  }

  final List<api.Prescription> prescriptions;
  final bool isLoading;
  final bool hasLoadedOnce;
  final String? errorMessage;
  final SigningReceipt? signingReceipt;
}
