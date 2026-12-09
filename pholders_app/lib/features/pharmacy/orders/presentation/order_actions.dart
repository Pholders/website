import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import '../../../../app/app_state.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../data/models/pharmacy_order.dart';
import '../redux/orders_actions.dart';

/// The buttons that move an order along, and the dialogs behind them.
///
/// Shared by the Orders list and the order detail page so both offer the same
/// steps, with the same checks, in the backend's order:
/// accept (with a price) -> [record claim] -> preparing -> ready -> collected.
class OrderActionButtons extends StatelessWidget {
  const OrderActionButtons({super.key, required this.order, this.busy = false});

  final PharmacyOrder order;

  /// True while a call for this order is in flight.
  final bool busy;

  static const Color _teal = Color(0xFF309CA3);
  static const Color _textDark = Color(0xFF1F2937);
  static const Color _textMuted = Color(0xFF6B7280);

  /// Sends an order change made with [done] as its result, and says how it
  /// went (SRS BR-040): a toast saying [success], or a dialog with the reason
  /// it failed. Without this a failure showed only when the list was empty.
  ///
  /// Both hang off the app's navigator rather than this row: the change can
  /// move the order out of the list, and the row with it, before the answer.
  Future<void> _send(
    BuildContext context,
    Completer<void> done,
    Object action, {
    required String success,
  }) async {
    final host = Navigator.of(context, rootNavigator: true).context;
    StoreProvider.of<AppState>(context).dispatch(action);
    try {
      await done.future;
    } catch (e) {
      if (host.mounted) {
        AppFeedback.error(host, e, title: 'Order ${order.reference} not updated');
      }
      return;
    }
    if (host.mounted) AppFeedback.success(host, success);
  }

  @override
  Widget build(BuildContext context) => _buildAction(context);

  /// A new order is accepted or declined; anything else moves one step along
  /// the backend's state machine. Nothing is offered when the order is
  /// finished or waiting on a medical aid claim.
  Widget _buildAction(BuildContext context) {
    if (busy) return const OrderPill(label: 'Working...', enabled: false);

    if (order.status == OrderStatus.pending) {
      // Wraps rather than overflowing when the column is narrow.
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          OrderPill(label: 'Accept', onTap: () => _confirmAccept(context)),
          OrderPill(
            label: 'Decline',
            danger: true,
            onTap: () => _confirmReject(context),
          ),
        ],
      );
    }

    if (order.needsClaim) {
      return OrderPill(label: 'Record claim', onTap: () => _recordClaim(context));
    }

    final next = order.nextStatus;
    if (next == null) {
      // Nothing left to do: say why, rather than leave a dash.
      return Text(
        switch (order.status) {
          OrderStatus.awaitingClaim => 'Awaiting the medical aid',
          OrderStatus.pickedUp => 'Completed',
          OrderStatus.cancelled => 'Cancelled',
          OrderStatus.rejected => 'Declined',
          _ => 'No action needed',
        },
        style: const TextStyle(fontSize: 12, color: _textMuted),
        overflow: TextOverflow.ellipsis,
      );
    }

    return OrderPill(
      label: switch (next) {
        OrderStatus.preparing => 'Start preparing',
        OrderStatus.ready => 'Mark ready',
        OrderStatus.pickedUp => 'Collected',
        _ => next.label,
      },
      onTap: next == OrderStatus.pickedUp
          ? () => _confirmCollected(context)
          : () {
              final done = Completer<void>();
              _send(
                context,
                done,
                SetOrderStatusAction(
                    orderId: order.id, status: next, result: done),
                success: 'Order ${order.reference} marked as ${next.label}.',
              );
            },
    );
  }

  /// Collecting is what dispenses the prescription, and it cannot be undone.
  void _confirmCollected(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Mark as collected?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
          '${order.reference} — ${order.patientName ?? 'Unknown patient'}\n\n'
          'This completes the order and dispenses the prescription. '
          'It cannot be undone.',
          style: const TextStyle(fontSize: 13, color: _textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _textMuted)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              final done = Completer<void>();
              _send(
                context,
                done,
                SetOrderStatusAction(
                  orderId: order.id,
                  status: OrderStatus.pickedUp,
                  result: done,
                ),
                success: 'Order ${order.reference} collected. The '
                    'prescription is marked as dispensed.',
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Collected'),
          ),
        ],
      ),
    );
  }

  /// Accepting quotes the order. The backend requires a total, medical aid
  /// orders included, so Accept stays off until one is entered.
  void _confirmAccept(BuildContext context) {
    final totalController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final total = parseRand(totalController.text);
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Accept this order?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${order.reference} — ${order.patientName ?? 'Unknown patient'}',
                  style: const TextStyle(fontSize: 14, color: _textDark),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: totalController,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Total',
                    prefixText: 'R ',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  order.isMedicalAid
                      ? 'The full price of the order. You record what the medical aid pays next.'
                      : 'The patient is told this amount when you accept.',
                  style: const TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child:
                    const Text('Cancel', style: TextStyle(color: _textMuted)),
              ),
              ElevatedButton(
                onPressed: total == null
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        final done = Completer<void>();
                        _send(
                          context,
                          done,
                          AcceptOrderAction(
                            orderId: order.id,
                            totalAmount: total,
                            result: done,
                          ),
                          success: order.isMedicalAid
                              ? 'Order ${order.reference} accepted. Record '
                                  "the medical aid's decision next."
                              : 'Order ${order.reference} accepted. The '
                                  'patient is told the total.',
                        );
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Accept'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Records the medical aid's decision. Until this is done a medical aid
  /// order cannot move on to preparing.
  void _recordClaim(BuildContext context) {
    final claimedController = TextEditingController(
      text: order.totalAmount?.toStringAsFixed(2) ?? '',
    );
    final paidController = TextEditingController();
    final numberController = TextEditingController();
    final reasonController = TextEditingController();
    var outcome = ClaimOutcome.approved;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final claimed = parseRand(claimedController.text);
          final paidText = paidController.text.trim();
          final paid = paidText.isEmpty ? null : parseRand(paidText);
          final rejected = outcome == ClaimOutcome.rejected;
          final canSave = claimed != null &&
              (paidText.isEmpty || paid != null) &&
              (!rejected || reasonController.text.trim().isNotEmpty);

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Record the claim',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${order.reference} — ${order.patientName ?? 'Unknown patient'}',
                    style: const TextStyle(fontSize: 14, color: _textDark),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ClaimOutcome>(
                    initialValue: outcome,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Medical aid decision',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: ClaimOutcome.approved,
                          child: Text('Approved')),
                      DropdownMenuItem(
                          value: ClaimOutcome.partial,
                          child: Text('Partly approved')),
                      DropdownMenuItem(
                          value: ClaimOutcome.paid, child: Text('Paid')),
                      DropdownMenuItem(
                          value: ClaimOutcome.rejected,
                          child: Text('Rejected')),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => outcome = v ?? outcome),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: numberController,
                    decoration: const InputDecoration(
                      labelText: 'Claim number (optional)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: claimedController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Amount claimed',
                      prefixText: 'R ',
                      isDense: true,
                    ),
                  ),
                  if (!rejected) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: paidController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Amount the medical aid pays',
                        prefixText: 'R ',
                        isDense: true,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: reasonController,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Reason given',
                        isDense: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    rejected
                        ? 'The patient is told the claim was rejected and can still pay themselves.'
                        : 'Whatever the medical aid does not pay becomes the patient\'s share.',
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child:
                    const Text('Cancel', style: TextStyle(color: _textMuted)),
              ),
              ElevatedButton(
                onPressed: !canSave
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        final done = Completer<void>();
                        _send(
                          context,
                          done,
                          RecordClaimAction(
                            orderId: order.id,
                            outcome: outcome,
                            amountClaimed: claimed,
                            amountPaid: rejected ? 0 : paid,
                            claimNumber: numberController.text.trim(),
                            rejectionReason:
                                rejected ? reasonController.text.trim() : null,
                            result: done,
                          ),
                          success: rejected
                              ? 'Claim for ${order.reference} recorded as '
                                  'rejected. The patient is told.'
                              : 'Claim for ${order.reference} recorded.',
                        );
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Declining needs a reason: it is what the patient is told.
  void _confirmReject(BuildContext context) {
    final reasonController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final reason = reasonController.text.trim();
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Decline this order?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${order.reference} — ${order.patientName ?? 'Unknown patient'}',
                  style: const TextStyle(fontSize: 14, color: _textDark),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'Out of stock',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'The patient sees this, so say what they should do next.',
                  style: TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: _textMuted)),
              ),
              ElevatedButton(
                onPressed: reason.isEmpty
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        final done = Completer<void>();
                        _send(
                          context,
                          done,
                          RejectOrderAction(
                            orderId: order.id,
                            reason: reason,
                            result: done,
                          ),
                          success: 'Order ${order.reference} declined. The '
                              'patient is told why.',
                        );
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Decline'),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Reads a rand amount as typed ("450", "450.5", "R 1 200,00"), or null when
/// it is not a usable price.
double? parseRand(String raw) {
  final cleaned = raw
      .replaceAll(RegExp(r'[Rr\s]'), '')
      .replaceAll(',', '.');
  final value = double.tryParse(cleaned);
  if (value == null || value.isNaN || value < 0) return null;
  return value;
}

class OrderPill extends StatelessWidget {
  const OrderPill({
    super.key,
    required this.label,
    this.onTap,
    this.danger = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool danger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isOn = enabled && onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(25),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: !isOn
              ? const Color(0xFFE5E7EB)
              : danger
                  ? const Color(0xFFFEE2E2)
                  : const Color(0xFF6DD0D8),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: Colors.black.withValues(alpha: 0.1)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: !isOn
                ? const Color(0xFF6B7280)
                : danger
                    ? const Color(0xFFB91C1C)
                    : Colors.white,
          ),
        ),
      ),
    );
  }
}
