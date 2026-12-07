import 'package:equatable/equatable.dart';

import '../../orders/data/models/pharmacy_order.dart';
import '../data/models/claimed_prescription.dart';

/// The pharmacy dispensing slice of the Redux store.
class DispensingState extends Equatable {
  const DispensingState({
    this.awaiting = const [],
    this.dispensed = const [],
    this.isLoading = false,
    this.hasLoadedOnce = false,
    this.errorMessage,
    this.busyIds = const {},
    this.openOrders = const {},
    this.ordersChecked = false,
  });

  factory DispensingState.initial() => const DispensingState();

  /// Claimed here, not yet handed over.
  final List<ClaimedPrescription> awaiting;

  /// Already handed over.
  final List<ClaimedPrescription> dispensed;

  final bool isLoading;

  /// False until the first fetch resolves, so an empty queue can be told
  /// apart from one that has not loaded.
  final bool hasLoadedOnce;

  final String? errorMessage;

  /// Prescriptions with a dispense call in flight.
  final Set<int> busyIds;

  /// Orders still being filled, by prescription id. A script with one is
  /// filled through the Orders page, where marking it collected dispenses it
  /// and tells the patient at each step. Dispensing it here directly would
  /// skip those messages and leave the order stuck.
  final Map<int, PharmacyOrder> openOrders;

  /// Whether [openOrders] could be read at all.
  final bool ordersChecked;

  /// The open order for [prescriptionId], if there is one.
  PharmacyOrder? orderFor(int prescriptionId) => openOrders[prescriptionId];

  DispensingState copyWith({
    List<ClaimedPrescription>? awaiting,
    List<ClaimedPrescription>? dispensed,
    bool? isLoading,
    bool? hasLoadedOnce,
    String? errorMessage,
    Set<int>? busyIds,
    Map<int, PharmacyOrder>? openOrders,
    bool? ordersChecked,
    bool clearError = false,
  }) {
    return DispensingState(
      awaiting: awaiting ?? this.awaiting,
      dispensed: dispensed ?? this.dispensed,
      isLoading: isLoading ?? this.isLoading,
      hasLoadedOnce: hasLoadedOnce ?? this.hasLoadedOnce,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      busyIds: busyIds ?? this.busyIds,
      openOrders: openOrders ?? this.openOrders,
      ordersChecked: ordersChecked ?? this.ordersChecked,
    );
  }

  @override
  List<Object?> get props =>
      [
        awaiting,
        dispensed,
        isLoading,
        hasLoadedOnce,
        errorMessage,
        busyIds,
        openOrders,
        ordersChecked,
      ];
}
