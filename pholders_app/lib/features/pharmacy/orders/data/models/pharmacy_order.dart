import 'package:equatable/equatable.dart';

/// Where an order sits in the pharmacy's workflow.
///
/// These are the backend's own values. `outForDelivery` deliberately has no
/// entry: the state machine has no such status, only a fulfilment type.
enum OrderStatus {
  pending,
  accepted,
  awaitingClaim,
  claimApproved,
  claimRejected,
  preparing,
  ready,
  pickedUp,
  cancelled,
  rejected,
  unknown,
}

extension OrderStatusX on OrderStatus {
  /// The value the backend expects back on a transition.
  String get wireName => switch (this) {
        OrderStatus.pending => 'pending',
        OrderStatus.accepted => 'accepted',
        OrderStatus.awaitingClaim => 'awaiting_claim',
        OrderStatus.claimApproved => 'claim_approved',
        OrderStatus.claimRejected => 'claim_rejected',
        OrderStatus.preparing => 'preparing',
        OrderStatus.ready => 'ready',
        OrderStatus.pickedUp => 'picked_up',
        OrderStatus.cancelled => 'cancelled',
        OrderStatus.rejected => 'rejected',
        OrderStatus.unknown => 'unknown',
      };

  String get label => switch (this) {
        OrderStatus.pending => 'New',
        OrderStatus.accepted => 'Accepted',
        OrderStatus.awaitingClaim => 'Awaiting claim',
        OrderStatus.claimApproved => 'Claim approved',
        OrderStatus.claimRejected => 'Claim rejected',
        OrderStatus.preparing => 'Preparing',
        OrderStatus.ready => 'Ready',
        OrderStatus.pickedUp => 'Collected',
        OrderStatus.cancelled => 'Cancelled',
        OrderStatus.rejected => 'Rejected',
        OrderStatus.unknown => 'Unknown',
      };

  /// Nothing more happens to an order in these states.
  bool get isTerminal =>
      this == OrderStatus.pickedUp ||
      this == OrderStatus.cancelled ||
      this == OrderStatus.rejected;
}

/// An order placed against a prescription at this pharmacy.
///
/// Shape from `GET /orders/pharmacy/queue`, which returns raw snake_case
/// columns plus the patient's name and the script reference.
class PharmacyOrder extends Equatable {
  const PharmacyOrder({
    required this.id,
    required this.status,
    this.prescriptionId,
    this.prescriptionNumber,
    this.patientName,
    this.patientPhone,
    this.paymentType,
    this.fulfillmentType,
    this.totalAmount,
    this.patientResponsibility,
    this.pharmacyNotes,
    this.rejectionReason,
    this.createdAt,
    this.updatedAt,
  });

  factory PharmacyOrder.fromJson(Map<String, dynamic> json) {
    final first = _str(json['patient_first_name']);
    final last = _str(json['patient_last_name']);
    final joined = [first, last].whereType<String>().join(' ').trim();
    // `GET /orders/:id` nests these instead of the queue's flat columns.
    final patient = json['patient'] is Map ? json['patient'] as Map : const {};
    final rx = json['prescription'] is Map ? json['prescription'] as Map : const {};
    final name = joined.isNotEmpty ? joined : (_str(patient['name']) ?? '');

    return PharmacyOrder(
      id: _int(json['id']) ?? 0,
      status: statusFrom(_str(json['status'])),
      prescriptionId: _int(json['prescription_id']),
      prescriptionNumber: _str(json['prescription_number']) ??
          _str(rx['prescription_number']),
      patientName: name.isEmpty ? null : name,
      patientPhone: _str(json['patient_phone']) ?? _str(patient['phone']),
      paymentType: _str(json['payment_type']),
      fulfillmentType: _str(json['fulfillment_type']),
      totalAmount: _double(json['total_amount']),
      patientResponsibility: _double(json['patient_responsibility']),
      pharmacyNotes: _str(json['pharmacy_notes']),
      rejectionReason: _str(json['rejection_reason']),
      createdAt: DateTime.tryParse(_str(json['created_at']) ?? ''),
      updatedAt: DateTime.tryParse(_str(json['updated_at']) ?? ''),
    );
  }

  final int id;
  final OrderStatus status;

  /// The prescription this order fills. Marking the order collected is what
  /// dispenses it, so the dispensing queue uses this to find its order.
  final int? prescriptionId;

  final String? prescriptionNumber;
  final String? patientName;
  final String? patientPhone;

  /// 'cash' or 'medical_aid'.
  final String? paymentType;

  /// Only 'pickup' for now.
  final String? fulfillmentType;

  final double? totalAmount;
  final double? patientResponsibility;
  final String? pharmacyNotes;
  final String? rejectionReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// "#10234", the reference a pharmacy reads out.
  String get reference => '#$id';

  /// "R450.00", or a dash before the pharmacy has quoted.
  String get totalLabel =>
      totalAmount == null ? '—' : 'R${totalAmount!.toStringAsFixed(2)}';

  /// What the patient still owes, which is the whole total on a self-pay
  /// order and only the gap on a medical aid one.
  String get dueLabel => patientResponsibility == null
      ? totalLabel
      : 'R${patientResponsibility!.toStringAsFixed(2)}';

  bool get isMedicalAid => paymentType == 'medical_aid';
  bool get isDelivery => fulfillmentType == 'delivery';

  /// True while this order is still being filled, so its prescription must
  /// go through the order rather than be dispensed directly.
  bool get isOpen => !status.isTerminal && status != OrderStatus.unknown;

  /// A medical aid order cannot be prepared until the claim outcome is
  /// recorded: the backend refuses with `CLAIM_REQUIRED`.
  bool get needsClaim =>
      isMedicalAid &&
      (status == OrderStatus.accepted || status == OrderStatus.awaitingClaim);

  /// The next status the pharmacy would move this to, or null when the order
  /// is finished or waiting on a claim to be recorded.
  OrderStatus? get nextStatus => switch (status) {
        OrderStatus.accepted when isMedicalAid => null,
        OrderStatus.accepted => OrderStatus.preparing,
        OrderStatus.claimApproved => OrderStatus.preparing,
        // A rejected claim does not end the order: the patient can still pay.
        OrderStatus.claimRejected => OrderStatus.preparing,
        OrderStatus.preparing => OrderStatus.ready,
        OrderStatus.ready => OrderStatus.pickedUp,
        _ => null,
      };

  @override
  List<Object?> get props => [id, status, totalAmount, patientResponsibility];

  static OrderStatus statusFrom(String? raw) => switch (raw) {
        'pending' => OrderStatus.pending,
        'accepted' => OrderStatus.accepted,
        'awaiting_claim' => OrderStatus.awaitingClaim,
        'claim_approved' => OrderStatus.claimApproved,
        'claim_rejected' => OrderStatus.claimRejected,
        'preparing' => OrderStatus.preparing,
        'ready' => OrderStatus.ready,
        'picked_up' => OrderStatus.pickedUp,
        'cancelled' => OrderStatus.cancelled,
        'rejected' => OrderStatus.rejected,
        _ => OrderStatus.unknown,
      };

  static String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static int? _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  static double? _double(dynamic v) {
    if (v is double) return v;
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '');
  }
}
