import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:redux/redux.dart';

import 'app/app_reducer.dart';
import 'app/app_state.dart';
import 'core/auth/auth_actions.dart';
import 'core/auth/auth_middleware.dart';
import 'core/auth/inactivity_watcher.dart';
import 'core/auth/token_storage.dart';
import 'core/di/service_locator.dart';
import 'core/network/api_client.dart';
import 'core/notifications/web_push_middleware.dart';
import 'core/realtime/pharmacy_live_middleware.dart';
import 'core/realtime/realtime_gateway.dart';
import 'core/notifications/web_push_service.dart';
import 'core/routing/app_router.dart';
import 'features/auth/data/doctor_auth_repository.dart';
import 'features/auth/data/pharmacy_auth_repository.dart';
import 'features/doctor/appointments/data/appointments_repository.dart';
import 'features/doctor/appointments/redux/appointments_middleware.dart';
import 'features/doctor/notifications/data/doctor_notifications_repository.dart';
import 'features/pharmacy/notifications/data/pharmacy_notifications_repository.dart';
import 'features/doctor/patients/data/patient_record_repository.dart';
import 'features/doctor/patients/redux/patient_records_middleware.dart';
import 'features/doctor/prescriptions/data/prescriptions_repository.dart';
import 'features/doctor/prescriptions/redux/prescriptions_middleware.dart';
import 'features/doctor/reviews/data/reviews_repository.dart';
import 'features/doctor/reviews/redux/reviews_middleware.dart';
import 'features/pharmacy/dispensing_queue/data/dispensing_repository.dart';
import 'features/pharmacy/dispensing_queue/redux/dispensing_middleware.dart';
import 'features/pharmacy/orders/data/orders_repository.dart';
import 'features/pharmacy/orders/redux/orders_middleware.dart';
import 'firebase_options.dart';
import 'shared/theme/app_theme.dart';
import 'shared/widgets/splash_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Use path-based URLs (e.g. /doctor/appointments instead of /#/doctor/appointments)
  usePathUrlStrategy();

  // Firebase, for Analytics. Page views are recorded by Analytics' enhanced
  // measurement as the URL changes. A failure here (an ad blocker, say) is
  // logged and the app starts without it.
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
    await FirebaseAnalytics.instance.logAppOpen();
  } catch (e) {
    debugPrint('Firebase did not start: $e');
  }

  // 1. Set up dependency injection
  await setupServiceLocator();

  // 2. Create the Redux store with the root reducer, initial state and the
  //    middleware that performs all authentication side effects.
  final store = Store<AppState>(
    appReducer,
    initialState: AppState.initial(),
    middleware: [
      ...createAuthMiddleware(
        doctorAuth: sl<DoctorAuthRepository>(),
        pharmacyAuth: sl<PharmacyAuthRepository>(),
        tokenStorage: sl<TokenStorage>(),
        beforeDoctorSignOut: sl<WebPushService>().signOut,
        beforePharmacySignOut: sl<WebPushService>().signOut,
      ),
      // This browser's notifications follow the doctor's session.
      ...createWebPushMiddleware(sl<WebPushService>()),
      ...createAppointmentsMiddleware(
        repository: sl<AppointmentsRepository>(),
      ),
      ...createPrescriptionsMiddleware(
        repository: sl<PrescriptionsRepository>(),
      ),
      ...createReviewsMiddleware(
        repository: sl<ReviewsRepository>(),
      ),
      ...createDispensingMiddleware(
        repository: sl<DispensingRepository>(),
        orders: sl<OrdersRepository>(),
      ),
      ...createPharmacyOrdersMiddleware(
        repository: sl<OrdersRepository>(),
      ),
      // Its own socket, not the order page's, so it lasts the session.
      ...createPharmacyLiveMiddleware(
        gateway: RealtimeGateway(),
        notifications: sl<PharmacyNotificationsRepository>(),
      ),
    ],
  );

  // Expose the store to the legacy HTTP interceptor and realtime clients.
  sl.registerSingleton<Store<AppState>>(store);

  // 3. Any 401/403 from the API means the JWT is gone or expired — drop the
  //    session so the router sends the user back to sign in.
  sl<ApiClient>().onUnauthorized =
      () => store.dispatch(const SessionExpiredAction());

  // 4. Browser notifications: a push that arrives while a tab is open brings
  //    the bell up to date.
  final push = sl<WebPushService>();
  push.received.listen((_) {
    if (store.state.authState.isDoctor) {
      sl<DoctorNotificationsRepository>().fetch(limit: 1).ignore();
    } else if (store.state.authState.role == 'pharmacy') {
      sl<PharmacyNotificationsRepository>().fetch(limit: 1).ignore();
    }
  });
  await push.start();

  // 5. Restore a previously stored session before the first frame is shown.
  store.dispatch(const AppStartedAction());

  runApp(PholdersApp(store: store));
}

/// Root widget of the PHolders application.
///
/// Provides the Redux [Store] to the entire widget tree via [StoreProvider],
/// and configures the [MaterialApp.router] with GoRouter.
class PholdersApp extends StatefulWidget {
  const PholdersApp({super.key, required this.store});
  final Store<AppState> store;

  @override
  State<PholdersApp> createState() => _PholdersAppState();
}

class _PholdersAppState extends State<PholdersApp> {
  late final _router = createRouter(widget.store);

  @override
  void initState() {
    super.initState();
    // Clicking a notification shown from an open tab opens its page here.
    sl<WebPushService>().openPath = _router.go;
  }

  @override
  Widget build(BuildContext context) {
    return StoreProvider<AppState>(
      store: widget.store,
      child: InactivityWatcher(
        store: widget.store,
        child: MaterialApp.router(
          title: 'PHolders',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          routerConfig: _router,
          // The splash screen, with its logo loader, covers signing in,
          // signing up, signing out and a session's first load.
          builder: (context, child) => SplashGate(child: child!),
        ),
      ),
    );
  }
}
