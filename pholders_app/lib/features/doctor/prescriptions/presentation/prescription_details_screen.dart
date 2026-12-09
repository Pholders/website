import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'package:pholders_app/core/di/service_locator.dart';
import 'package:pholders_app/core/network/api_exception.dart';
import 'package:pholders_app/features/doctor/prescriptions/data/prescriptions_repository.dart';
import 'package:pholders_app/features/doctor/prescriptions/presentation/prescriptions_screen.dart';

import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/detail_header.dart';

// ─── Prescription Details Screen ──────────────────────────────────────────────
class PrescriptionDetailsScreen extends StatefulWidget {
  const PrescriptionDetailsScreen({
    super.key,
    required this.prescription,
    required this.onBack,
    this.track,
    this.trackAside = false,
  });
  final Prescription prescription;
  final VoidCallback onBack;

  /// This prescription's own steps: down the left of the details when
  /// [trackAside], otherwise across above them.
  final Widget? track;
  final bool trackAside;

  @override
  State<PrescriptionDetailsScreen> createState() =>
      _PrescriptionDetailsScreenState();
}

class _PrescriptionDetailsScreenState extends State<PrescriptionDetailsScreen> {
  /// True while a PDF is being fetched, so the two buttons can be held shut
  /// rather than firing a second request on an impatient double-click.
  bool _busy = false;

  Prescription get prescription => widget.prescription;

  /// The sample rows carry ids like `RX001`, so there is nothing on the
  /// server to fetch. Null disables the buttons instead of failing on tap.
  int? get _serverId => int.tryParse(prescription.id);

  Future<void> _withPdf(
    Future<void> Function(Uint8List bytes) use, {
    required bool forPrinting,
  }) async {
    final id = _serverId;
    if (id == null || _busy) return;

    setState(() => _busy = true);
    try {
      final bytes = await sl<PrescriptionsRepository>()
          .fetchPdf(id, forPrinting: forPrinting);
      if (!mounted) return;
      await use(bytes);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppFeedback.error(context, e, title: 'Prescription PDF not ready');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _withPdf(
        forPrinting: false,
        (bytes) => Printing.sharePdf(
          bytes: bytes,
          filename: 'prescription-${prescription.dosage}.pdf',
        ),
      );

  Future<void> _print() => _withPdf(
        forPrinting: true,
        (bytes) => Printing.layoutPdf(onLayout: (_) async => bytes),
      );

  @override
  Widget build(BuildContext context) {
    final rx = prescription;
    final issued = rx.issuedOn;
    final facts = <Widget>[
      _PxDetailField(label: 'Patient', value: rx.patientName),
      // The list the app reads carries no medicines; the diagnosis and the
      // reference are what it does carry. The medicines are in the PDF.
      _PxDetailField(label: 'Diagnosis', value: rx.medication),
      _PxDetailField(label: 'Reference', value: rx.dosage),
      _PxDetailField(
        label: 'Date issued',
        value: issued == null ? rx.dateIssued : _longDate(issued),
      ),
      _PxDetailField(
        label: 'Status',
        child: Align(
          alignment: Alignment.centerLeft,
          child: _StatusPill(status: rx.status),
        ),
      ),
      if (rx.note != null)
        _PxDetailField(
          label: rx.status == RxStatus.revoked ? 'Revoked' : 'Dispensing',
          value: rx.note!,
        ),
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text(
          'The medicines on this prescription are in its document: '
          'download or print it with the buttons above.',
          style: TextStyle(fontSize: 13, color: RxColors.textSecondary),
        ),
      ),
    ];

    // As an order's or a script's on the pharmacy side: the way back, the
    // patient's name and share and print head the page; only the details
    // scroll, in their card below.
    // Share and print both fetch the real document from the server: the
    // same PDF the patient gets, so the two can never disagree. There is no
    // edit: a written prescription cannot be altered; revoking it is the
    // way back.
    final header = DetailHeader(
      title: rx.patientName,
      titleKey: const ValueKey('rx-title'),
      onBack: widget.onBack,
      actions: [
        _IconBtn(
          icon: Icons.share_outlined,
          tooltip: 'Download a copy',
          onTap: _serverId == null || _busy ? null : _share,
        ),
        _IconBtn(
          icon: Icons.print_outlined,
          tooltip: 'Print',
          onTap: _serverId == null || _busy ? null : _print,
        ),
      ],
    );

    return LayoutBuilder(builder: (context, c) {
      // Given a height, the card fills it and its fields scroll inside;
      // otherwise the card grows with them.
      final fill = c.hasBoundedHeight && c.maxHeight >= 360;
      final card = Container(
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF6DD0D8),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: fill
              ? ListView(
                  key: const ValueKey('rx-details-scroll'),
                  padding: const EdgeInsets.fromLTRB(24, 18, 36, 18),
                  children: facts,
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: facts,
                  ),
                ),
        ),
      );

      return Material(
        color: Colors.transparent,
        child: fill
            ? Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 16),
                    if (widget.track != null && widget.trackAside)
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(width: 210, child: widget.track),
                            const SizedBox(width: 16),
                            Expanded(child: card),
                          ],
                        ),
                      )
                    else ...[
                      if (widget.track != null) ...[
                        widget.track!,
                        const SizedBox(height: 12),
                      ],
                      Expanded(child: card),
                    ],
                  ],
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 16),
                    if (widget.track != null) ...[
                      widget.track!,
                      const SizedBox(height: 12),
                    ],
                    card,
                  ],
                ),
              ),
      );
    });
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "22 Oct 2026".
  static String _longDate(DateTime d) {
    final l = d.toLocal();
    return '${l.day} ${_months[l.month - 1]} ${l.year}';
  }
}

/// The status as the table shows it: a solid pill, white text.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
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
      width: 104,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
    );
  }
}

// ─── Detail field ─────────────────────────────────────────────────────────────
/// A label over its pale teal box, as on a medication's details.
class _PxDetailField extends StatelessWidget {
  const _PxDetailField({required this.label, this.value, this.child})
      : assert(value != null || child != null);
  final String label;
  final String? value;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 15, color: Color(0xFF8A8A8A))),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: const Color(0xFFDDF3F5),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFC9E9EC)),
            ),
            child: child ??
                SelectableText(value!,
                    style: const TextStyle(
                        fontSize: 18, color: Color(0xFF6C7A7B))),
          ),
        ],
      ),
    );
  }
}

// ─── Icon button ──────────────────────────────────────────────────────────────
class _IconBtn extends StatefulWidget {
  const _IconBtn({required this.icon, required this.onTap, this.tooltip});
  final IconData icon;

  /// Null disables the button: it greys out and stops responding, rather
  /// than looking live and doing nothing when tapped.
  final Future<void> Function()? onTap;
  final String? tooltip;

  @override
  State<_IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<_IconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;

    final button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = enabled),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: enabled ? () => widget.onTap!() : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: _hovered ? RxColors.tealLight : RxColors.bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: RxColors.border),
          ),
          child: Icon(widget.icon,
              size: 16,
              color: !enabled
                  ? RxColors.textSecondary.withValues(alpha: 0.4)
                  : _hovered
                      ? RxColors.teal
                      : RxColors.textSecondary),
        ),
      ),
    );

    if (widget.tooltip == null) return button;
    return Tooltip(
      message: enabled ? widget.tooltip! : '${widget.tooltip!}: please wait',
      child: button,
    );
  }
}
