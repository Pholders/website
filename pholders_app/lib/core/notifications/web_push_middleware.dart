import 'package:redux/redux.dart';

import '../../app/app_state.dart';
import '../../shared/constants/app_constants.dart';
import '../auth/auth_actions.dart';
import 'web_push_service.dart';

/// Keeps this browser's notifications in step with the session: registered
/// again when a doctor or pharmacy signs in or comes back, dropped when the session
/// expires. Signing out is handled by the auth middleware, which unregisters
/// before the session goes.
List<Middleware<AppState>> createWebPushMiddleware(WebPushService push) {
  return [
    (Store<AppState> store, dynamic action, NextDispatcher next) {
      next(action);
      final role = switch (action) {
        LoginSuccessAction(:final role) => role,
        RestoreSessionAction(:final role) => role,
        _ => null,
      };
      if (role == AppConstants.roleDoctor ||
          role == AppConstants.rolePharmacy) {
        push.useRole(role!);
        push.syncIfAllowed();
        // Only a real sign-in offers notifications, not a page reload.
        if (action is LoginSuccessAction) push.markSignedIn();
      } else if (action is SessionExpiredAction) {
        push.forget();
      }
    },
  ];
}
