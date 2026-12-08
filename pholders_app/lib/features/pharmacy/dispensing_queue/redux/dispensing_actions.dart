import 'dart:async';

import '../../orders/data/models/pharmacy_order.dart';
import '../data/models/claimed_prescription.dart';

/// Dispatched when the dispensing queue opens or is refreshed.
class LoadDispensingQueueAction {
  const LoadDispensingQueueAction();
}

/// Dispatched when both lists arrive.
class DispensingQueueLoadedAction {
  const DispensingQueueLoadedAction({
    required this.awaiting,
    required this.dispensed,
    this.openOrders = const {},
    this.ordersChecked = true,
  });

  final List<ClaimedPrescription> awaiting;
  final List<ClaimedPrescription> dispensed;

  /// Orders still being filled, by the prescription they fill.
  final Map<int, PharmacyOrder> openOrders;

  /// False when the order queue could not be read, so the page cannot tell
  /// whether a script has an order.
  final bool ordersChecked;
}

/// Dispatched when the queue cannot be loaded.
class DispensingQueueFailedAction {
  const DispensingQueueFailedAction({required this.errorMessage});
  final String errorMessage;
}

/// Dispatched when the pharmacy hands the medicine over.
class DispensePrescriptionAction {
  const DispensePrescriptionAction({
    required this.prescriptionId,
    this.notes,
    this.result,
  });
  final int prescriptionId;
  final String? notes;

  /// Completes once the dispense is saved, or with the error if it is not,
  /// so the screen can confirm it (SRS BR-040).
  final Completer<void>? result;
}

/// Dispatched when a dispense fails, so the row can say why.
class DispenseFailedAction {
  const DispenseFailedAction({
    required this.prescriptionId,
    required this.errorMessage,
  });
  final int prescriptionId;
  final String errorMessage;
}
