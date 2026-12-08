import 'dart:async';

import '../data/models/pharmacy_order.dart';
import '../data/orders_repository.dart' show ClaimOutcome;

export '../data/orders_repository.dart' show ClaimOutcome;

/// Dispatched when the orders page opens or is refreshed.
class LoadPharmacyOrdersAction {
  const LoadPharmacyOrdersAction();
}

/// Dispatched when the queue arrives.
class PharmacyOrdersLoadedAction {
  const PharmacyOrdersLoadedAction({required this.orders});
  final List<PharmacyOrder> orders;
}

/// Dispatched when the queue cannot be loaded.
class PharmacyOrdersFailedAction {
  const PharmacyOrdersFailedAction({required this.errorMessage});
  final String errorMessage;
}

/// Dispatched when the pharmacy takes an order on.
class AcceptOrderAction {
  const AcceptOrderAction({
    required this.orderId,
    required this.totalAmount,
    this.patientResponsibility,
    this.result,
  });
  final int orderId;
  final double totalAmount;
  final double? patientResponsibility;
  /// Completes once the change is saved, or with the error if it is not, so
  /// the screen can say how it went (SRS BR-040).
  final Completer<void>? result;
}

/// Dispatched when the pharmacy records a medical aid's decision.
class RecordClaimAction {
  const RecordClaimAction({
    required this.orderId,
    required this.outcome,
    required this.amountClaimed,
    this.amountPaid,
    this.claimNumber,
    this.rejectionReason,
    this.result,
  });
  final int orderId;
  final ClaimOutcome outcome;
  final double amountClaimed;
  final double? amountPaid;
  final String? claimNumber;
  final String? rejectionReason;

  /// Completes once the change is saved, or with the error if it is not, so
  /// the screen can say how it went (SRS BR-040).
  final Completer<void>? result;
}

/// Dispatched when the pharmacy declines one.
///
/// The reason reaches the patient, so it is not optional here.
class RejectOrderAction {
  const RejectOrderAction({
    required this.orderId,
    required this.reason,
    this.result,
  });
  final int orderId;
  final String reason;
  /// Completes once the change is saved, or with the error if it is not, so
  /// the screen can say how it went (SRS BR-040).
  final Completer<void>? result;
}

/// Dispatched to move an order to its next state.
class SetOrderStatusAction {
  const SetOrderStatusAction({
    required this.orderId,
    required this.status,
    this.result,
  });
  final int orderId;
  final OrderStatus status;
  /// Completes once the change is saved, or with the error if it is not, so
  /// the screen can say how it went (SRS BR-040).
  final Completer<void>? result;
}

/// Dispatched when an order action fails, so the row can say why.
class OrderActionFailedAction {
  const OrderActionFailedAction({
    required this.orderId,
    required this.errorMessage,
  });
  final int orderId;
  final String errorMessage;
}
