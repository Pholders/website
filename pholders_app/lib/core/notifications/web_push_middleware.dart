import 'package:redux/redux.dart';

import '../../app/app_state.dart';
import '../../shared/constants/app_constants.dart';
import '../auth/auth_actions.dart';
import 'web_push_service.dart';

/// Keeps this browser's notifications in step with the session: registered
/// again when a doctor signs in or comes back, dropped when the session
/// expires. Signing out is handled by the auth middleware, which unregisters
/// before the session goes.
List<Middleware<AppState>> createWebPushMiddleware(WebPushService push) {
  return [
    (Store<AppState> store, dynamic action, NextDispatcher next) {
      next(action);
      final doctorSignedIn = switch (action) {
        LoginSuccessAction(:final role) => role == AppConstants.roleDoctor,
        RestoreSessionAction(:final role) => role == AppConstants.roleDoctor,
        _ => false,
      };
      if (doctorSignedIn) {
        push.syncIfAllowed();
      } else if (action is SessionExpiredAction) {
        push.forget();
      }
    },
  ];
}
