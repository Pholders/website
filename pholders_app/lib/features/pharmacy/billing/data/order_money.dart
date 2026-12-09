import '../../orders/data/models/pharmacy_order.dart';

/// Where an order stands for payment, from the pharmacy's side.
///
/// The backend keeps no separate billing record for a pharmacy: each order
/// carries its total, how it is paid (cash or medical aid), and once a
/// medical aid claim is recorded, what the patient still owes
/// (`patient_responsibility`). The patient pays at the counter when they
/// collect, so a collected order is a paid one.
enum PaymentStage {
  /// Not priced yet: the pharmacy quotes when it accepts.
  notQuoted('Not quoted'),

  /// A medical aid order whose claim outcome is not recorded yet.
  claimToRecord('Claim to record'),

  /// The scheme turned the claim down; the patient owes the whole total.
  claimRejected('Claim rejected'),

  /// Priced and under way: the patient pays when they collect.
  awaitingPayment('Awaiting payment'),

  /// Collected, and paid at the counter.
  paid('Paid'),

  /// Cancelled or declined: nothing is owed.
  cancelled('Cancelled');

  const PaymentStage(this.label);
  final String label;
}

extension OrderMoney on PharmacyOrder {
  PaymentStage get paymentStage => switch (status) {
        OrderStatus.pickedUp => PaymentStage.paid,
        OrderStatus.cancelled || OrderStatus.rejected => PaymentStage.cancelled,
        OrderStatus.claimRejected => PaymentStage.claimRejected,
        _ when totalAmount == null => PaymentStage.notQuoted,
        _ when needsClaim => PaymentStage.claimToRecord,
        _ => PaymentStage.awaitingPayment,
      };

  /// What the scheme pays: the total less the patient's share, once the
  /// claim is recorded. Nothing on cash, or before the claim, or when the
  /// claim was rejected.
  double get schemePays {
    final total = totalAmount;
    final share = patientResponsibility;
    if (!isMedicalAid || total == null || share == null) return 0;
    if (status == OrderStatus.claimRejected) return 0;
    return (total - share).clamp(0, total).toDouble();
  }

  /// What the patient pays at the counter: the whole total on cash, or
  /// before a claim is recorded; their share after it.
  double get patientPays {
    final total = totalAmount ?? 0;
    if (status == OrderStatus.claimRejected) return total;
    return patientResponsibility ?? total;
  }

  /// "Cash" or "Medical aid".
  String get paymentLabel => isMedicalAid ? 'Medical aid' : 'Cash';
}

/// "R1 250.00".
String rands(double amount) {
  final fixed = amount.toStringAsFixed(2);
  final whole = fixed.split('.').first;
  final grouped = whole.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]} ');
  return 'R$grouped.${fixed.split('.').last}';
}

/// The page's totals.
class BillingTotals {
  BillingTotals(Iterable<PharmacyOrder> orders) {
    for (final o in orders) {
      switch (o.paymentStage) {
        case PaymentStage.paid:
          collected += o.patientPays;
          schemes += o.schemePays;
        case PaymentStage.awaitingPayment:
          awaiting += o.patientPays;
          schemes += o.schemePays;
        case PaymentStage.claimRejected:
          awaiting += o.patientPays;
        case PaymentStage.claimToRecord:
          claimsToRecord++;
        case PaymentStage.notQuoted || PaymentStage.cancelled:
          break;
      }
    }
  }

  /// Paid by patients at the counter, on collected orders.
  double collected = 0;

  /// Still to be paid by patients, on priced orders under way.
  double awaiting = 0;

  /// Covered by medical aid schemes, on orders whose claim was approved.
  double schemes = 0;

  /// Medical aid orders waiting for their claim to be recorded.
  int claimsToRecord = 0;
}
