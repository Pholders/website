import 'package:redux/redux.dart';

import '../../../../app/app_state.dart';
import '../../../../core/network/api_exception.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../orders/data/orders_repository.dart';
import '../data/dispensing_repository.dart';
import 'dispensing_actions.dart';

/// Middleware performing the pharmacy dispensing calls.
List<Middleware<AppState>> createDispensingMiddleware({
  required DispensingRepository repository,
  required OrdersRepository orders,
}) {
  /// Orders still being filled, by the prescription they fill.
  ///
  /// Null when the queue cannot be read: the page then cannot rule out an
  /// order, and says so rather than offering a dispense that may be wrong.
  Future<Map<int, PharmacyOrder>?> openOrders() async {
    try {
      final queue = await orders.fetchQueue(limit: 200);
      return openOrdersByPrescription(queue);
    } on ApiException {
      return null;
    }
  }

  Future<void> load(Store<AppState> store) async {
    try {
      final awaitingFuture = repository.fetchClaimed();
      final ordersFuture = openOrders();
      final awaiting = await awaitingFuture;
      final open = await ordersFuture;
      // History is secondary: a pharmacy can still work if it fails, so it
      // never takes the queue down with it.
      List<dynamic> dispensed = const [];
      try {
        dispensed = await repository.fetchDispensed();
      } on ApiException {
        dispensed = const [];
      }

      store.dispatch(DispensingQueueLoadedAction(
        awaiting: awaiting,
        dispensed: dispensed.cast(),
        openOrders: open ?? const {},
        ordersChecked: open != null,
      ));
    } on ApiException catch (e) {
      store.dispatch(DispensingQueueFailedAction(errorMessage: e.message));
    }
  }

  Future<void> dispense(
    Store<AppState> store,
    DispensePrescriptionAction action,
  ) async {
    try {
      await repository.dispense(action.prescriptionId, notes: action.notes);
    } on ApiException catch (e) {
      store.dispatch(DispenseFailedAction(
        prescriptionId: action.prescriptionId,
        errorMessage: e.message,
      ));
      await load(store);
      action.result?.completeError(e);
      return;
    }
    // Dispensing moves it between both lists, so refetch rather than
    // guessing what the server now holds. It is saved either way.
    await load(store);
    action.result?.complete();
  }

  void middleware(Store<AppState> store, dynamic action, NextDispatcher next) {
    next(action);
    if (action is LoadDispensingQueueAction) {
      load(store);
    } else if (action is DispensePrescriptionAction) {
      dispense(store, action);
    }
  }

  return [middleware];
}

/// Indexes the orders still being filled by their prescription. Finished,
/// cancelled and rejected orders are left out: once an order is over, a
/// script still awaiting collection may be dispensed directly.
Map<int, PharmacyOrder> openOrdersByPrescription(List<PharmacyOrder> queue) {
  return {
    for (final o in queue)
      if (o.isOpen && o.prescriptionId != null) o.prescriptionId!: o,
  };
}
