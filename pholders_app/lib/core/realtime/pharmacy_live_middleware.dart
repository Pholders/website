import 'package:redux/redux.dart';

import '../../app/app_state.dart';
import '../../features/doctor/notifications/data/doctor_notifications_repository.dart';
import '../../features/pharmacy/notifications/data/pharmacy_notifications_repository.dart';
import '../../features/pharmacy/orders/redux/orders_actions.dart';
import '../../shared/constants/app_constants.dart';
import '../auth/auth_actions.dart';
import 'realtime_gateway.dart';

/// While a pharmacy is signed in, a socket brings what happens to it as it
/// happens, with no polling:
///
/// * `notification:new` puts the notification on the bell and at the top of
///   an open Notifications page;
/// * the order events (`order:incoming` and the rest) reload the orders, so
///   the dashboard, Manage Orders and Prescriptions catch up.
///
/// It opens when a pharmacy signs in or comes back, and closes when the
/// session ends.
List<Middleware<AppState>> createPharmacyLiveMiddleware({
  required RealtimeGateway gateway,
  required PharmacyNotificationsRepository notifications,
}) {
  return [
    (Store<AppState> store, dynamic action, NextDispatcher next) {
      next(action);
      final (token, role) = switch (action) {
        LoginSuccessAction(:final token, :final role) => (token, role),
        RestoreSessionAction(:final token, :final role) => (token, role),
        _ => (null, null),
      };
      if (token != null) {
        if (role != AppConstants.rolePharmacy) {
          gateway.disconnect();
          return;
        }
        gateway.connect(
          token,
          onNotification: (json) =>
              notifications.receive(DoctorNotification.fromJson(json)),
          onOrderEvent: (_, __) =>
              store.dispatch(const LoadPharmacyOrdersAction()),
          // Whatever was missed while the socket was down.
          onReconnect: () {
            notifications.refreshUnread().catchError((_) {});
            store.dispatch(const LoadPharmacyOrdersAction());
          },
        );
      } else if (action is LogoutAction ||
          action is LogoutCompletedAction ||
          action is SessionExpiredAction) {
        gateway.disconnect();
      }
    },
  ];
}
