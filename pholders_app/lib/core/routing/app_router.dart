import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:redux/redux.dart';

import '../../app/app_state.dart';
import '../../shared/constants/app_constants.dart';
import 'app_routes.dart';

// ─── Auth pages ──────────────────────────────────────────────────────────────
import '../../features/auth/presentation/splash_page.dart';
import '../../features/auth/presentation/landing_page.dart';
import '../../features/auth/presentation/doctor_register_step2_page.dart';
import '../../features/auth/data/models/doctor_registration_draft.dart';
import '../../features/auth/presentation/verify_account_page.dart';
import '../../features/auth/presentation/forgot_password_page.dart';
import '../../features/public/presentation/features_page.dart';
import '../../features/public/presentation/about_page.dart';
import '../../features/public/presentation/services_page.dart';
import '../../features/public/presentation/how_it_works_page.dart';
import '../../features/public/presentation/contact_page.dart';

// ─── Doctor pages ─────────────────────────────────────────────────────────────
import '../../features/doctor/dashboard/presentation/doctor_dashboard_page.dart';
import '../../features/doctor/patients/presentation/patient_list_page.dart';
import '../../features/doctor/patients/presentation/patient_detail_page.dart';
import '../../features/doctor/patients/presentation/patient_medication_page.dart';
import '../../features/doctor/patients/presentation/patient_medication_detail_page.dart';
import '../../features/doctor/patients/presentation/patient_prescriptions_page.dart';
import '../../features/doctor/patients/presentation/patient_prescription_detail_page.dart';
import '../../features/doctor/patients/presentation/patient_appointments_page.dart';
import '../../features/doctor/patients/presentation/patient_documents_page.dart';
import '../../features/doctor/patients/presentation/patient_history_page.dart';
import '../../features/doctor/prescriptions/presentation/prescriptions_list_page.dart';
import '../../features/doctor/prescriptions/presentation/prescription_detail_page.dart';
import '../../features/doctor/prescriptions/presentation/new_prescription_page.dart';
import '../../features/doctor/prescriptions/presentation/preview_prescription_page.dart';
import '../../features/doctor/prescriptions/presentation/search_scripts_page.dart';
import '../../features/doctor/sick_notes/presentation/sick_notes_page.dart';
import '../../features/doctor/appointments/presentation/appointments_page.dart';
import '../../features/doctor/billing/presentation/billing_page.dart';
import '../../features/doctor/notifications/presentation/notifications_page.dart';
import '../../features/pharmacy/notifications/presentation/pharmacy_notifications_page.dart';
import '../../features/doctor/settings/presentation/settings_page.dart';
import '../../features/doctor/settings/presentation/account_settings.dart';
import '../../features/doctor/settings/presentation/practice_settings.dart';
import '../../features/doctor/settings/presentation/security_settings.dart';
import '../../features/doctor/settings/presentation/preferences_settings.dart';
import '../../features/doctor/settings/presentation/login_activity.dart';
import '../../features/public/presentation/qr_prescription_page.dart';
import '../../features/doctor/settings/presentation/support_legal_settings.dart';

// ─── Pharmacy pages ───────────────────────────────────────────────────────────
import '../../features/pharmacy/dashboard/presentation/pharmacy_dashboard_page.dart';
import '../../features/pharmacy/prescriptions/presentation/pharmacy_prescriptions_page.dart';
import '../../features/pharmacy/orders/presentation/orders_page.dart';
import '../../features/pharmacy/inventory/presentation/inventory_page.dart';
import '../../features/pharmacy/dispensing_queue/presentation/dispensing_queue_page.dart';
import '../../features/pharmacy/patients/presentation/pharmacy_patients_page.dart';
import '../../features/pharmacy/billing/presentation/pharmacy_billing_page.dart';
import '../../features/pharmacy/reports/presentation/pharmacy_reports_page.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_details_page.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_personal_info_page.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_settings_page.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_professional_page.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_profile_page.dart';
import '../../features/pharmacy/settings/presentation/pharmacy_notification_settings_page.dart';

// ─── Shell layouts ────────────────────────────────────────────────────────────
import '../../shared/widgets/shell_layout.dart';

/// Builds and returns the [GoRouter] instance.
///
/// The router reads auth state from the Redux [Store] to handle redirects.
/// All route strings come from [AppRoutes] — never hardcoded here.
/// Several settings screens are one widget holding two or more panels chosen
/// by `?tab=`. The links have always carried the query string; nothing read it.
int _tab(GoRouterState state) =>
    int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;

/// /get-started, /login and /register share this page key. The Navigator
/// then treats them as one page and updates it in place rather than replacing
/// it, so [LandingPage] keeps its state and animates between the doctors, the
/// sign-in form and the signup form.
const _landingPageKey = ValueKey('public-landing');

Page<void> _landingPage(LandingPanel panel) => NoTransitionPage(
      key: _landingPageKey,
      child: LandingPage(panel: panel),
    );

/// The list and one of its items share a page key, as the landing pages
/// do: opening an order or a script updates Manage Orders or Prescriptions
/// in place, the table giving way to the details and the track to the
/// item's own steps, rather than opening a new page.
const _ordersPageKey = ValueKey('pharmacy-orders');
const _scriptsPageKey = ValueKey('pharmacy-prescriptions');

Page<void> _ordersPage(String? orderId) => NoTransitionPage(
      key: _ordersPageKey,
      child: OrdersPage(openOrderId: orderId),
    );

Page<void> _scriptsPage(String? prescriptionId) => NoTransitionPage(
      key: _scriptsPageKey,
      child: PharmacyPrescriptionsPage(openPrescriptionId: prescriptionId),
    );

GoRouter createRouter(Store<AppState> store) {
  return GoRouter(
    // Let GoRouter use the browser URL instead of forcing splash.
    // initialLocation: AppRoutes.splash,
    debugLogDiagnostics: true,
    // Re-run [_guard] whenever the auth slice changes (login, logout, or the
    // stored session finishing its restore).
    refreshListenable: _AuthChangeNotifier(store),
    redirect: (context, state) => _guard(store, state),
    routes: [
      // ─── Public routes ──────────────────────────────────────────────────────
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashPage(),
      ),
      // Landing, Login and Signup are one page: [_landingPage] keeps it under
      // a single key, so moving between them swaps the teal circle's contents
      // in place.
      GoRoute(
        path: AppRoutes.landing,
        pageBuilder: (context, state) => _landingPage(LandingPanel.landing),
      ),
      // Public: opened by scanning a prescription QR or following its link.
      // Outside the shell and outside the guard, which only covers /doctor
      // and /pharmacy — whoever holds the link holds the prescription.
      GoRoute(
        path: AppRoutes.prescriptionQr,
        builder: (context, state) => QrPrescriptionPage(
          token: state.pathParameters['token'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => _landingPage(LandingPanel.login),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => _landingPage(LandingPanel.signup),
      ),
      GoRoute(
        path: AppRoutes.registerStep2,
        // Step 1 hands the personal details across as `extra`.
        builder: (context, state) => DoctorRegisterStep2Page(
          draft: state.extra as DoctorRegistrationDraft?,
        ),
      ),
      GoRoute(
        path: AppRoutes.verifyAccount,
        builder: (context, state) => const VerifyAccountPage(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.features,
        builder: (context, state) => const FeaturesPage(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutPage(),
      ),
      GoRoute(
        path: AppRoutes.services,
        builder: (context, state) => const ServicesPage(),
      ),
      GoRoute(
        path: AppRoutes.howItWorks,
        builder: (context, state) => const HowItWorksPage(),
      ),
      GoRoute(
        // Support is answered by the Contact page, which has the support
        // inbox; the old link keeps working.
        path: AppRoutes.support,
        builder: (context, state) => const ContactPage(),
      ),
      GoRoute(
        path: AppRoutes.contact,
        builder: (context, state) => const ContactPage(),
      ),

      // ─── Doctor shell (authenticated, role = doctor) ─────────────────────────
      ShellRoute(
        builder: (context, state, child) => ShellLayout(
          role: AppConstants.roleDoctor,
          child: child,
        ),
        routes: [
          GoRoute(
            path: AppRoutes.doctorDashboard,
            builder: (context, state) => const DoctorDashboardPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorPatients,
            builder: (context, state) => const PatientListPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientDetail,
            builder: (context, state) => PatientDetailPage(
              patientId: state.pathParameters['patientId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientMedication,
            builder: (context, state) => PatientMedicationPage(
              patientId: state.pathParameters['patientId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientMedicationDetail,
            builder: (context, state) => PatientMedicationDetailPage(
              patientId: state.pathParameters['patientId']!,
              medicationId: state.pathParameters['medicationId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientPrescriptions,
            builder: (context, state) => PatientPrescriptionsPage(
              patientId: state.pathParameters['patientId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientPrescriptionDetail,
            builder: (context, state) => PatientPrescriptionDetailPage(
              patientId: state.pathParameters['patientId']!,
              prescriptionId: state.pathParameters['prescriptionId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientAppointments,
            builder: (context, state) => PatientAppointmentsPage(
              patientId: state.pathParameters['patientId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientDocuments,
            builder: (context, state) => PatientDocumentsPage(
              patientId: state.pathParameters['patientId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPatientHistory,
            builder: (context, state) => PatientHistoryPage(
              patientId: state.pathParameters['patientId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorPrescriptions,
            builder: (context, state) => const PrescriptionsListPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorPrescriptionDetail,
            builder: (context, state) => PrescriptionDetailPage(
              prescriptionId: state.pathParameters['prescriptionId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.doctorNewPrescription,
            builder: (context, state) => const NewPrescriptionPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorPreviewPrescription,
            builder: (context, state) => const PreviewPrescriptionPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorSearchScripts,
            builder: (context, state) => const SearchScriptsPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorSickNotes,
            builder: (context, state) => const SickNotesPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorAppointments,
            builder: (context, state) => const AppointmentsPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorBilling,
            builder: (context, state) => const BillingPage(),
          ),
          // The top bar's bell links here; without the route it led to a
          // blank page.
          GoRoute(
            path: AppRoutes.doctorNotifications,
            builder: (context, state) => const DoctorNotificationsPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorSettings,
            builder: (context, state) => const SettingsPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsProfile,
            builder: (context, state) => const AccountSettings(),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsProfessional,
            // Both halves of Account settings are one widget picked by tab, so
            // without this the Professional Details link showed Personal
            // Information.
            builder: (context, state) => const AccountSettings(initialTab: 1),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsFees,
            builder: (context, state) => const PracticeSettings(),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsPractice,
            builder: (context, state) =>
                PracticeSettings(initialTab: _tab(state)),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsNotifications,
            builder: (context, state) => const PreferencesSettings(),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsPreferences,
            builder: (context, state) =>
                PreferencesSettings(initialTab: _tab(state)),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsSupportLegal,
            builder: (context, state) =>
                SupportLegalSettings(initialTab: _tab(state)),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsSecurity,
            builder: (context, state) => const SecuritySettingsPage(),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsDevices,
            // Without the tab the Device Management link opened Security
            // Settings.
            builder: (context, state) =>
                const SecuritySettingsPage(initialTab: 1),
          ),
          GoRoute(
            path: AppRoutes.doctorSettingsLoginActivity,
            builder: (context, state) => const LoginActivityPage(),
          ),
          // Linked Services was a placeholder with nothing to link, and is
          // gone from settings. Its old address leads to the settings home.
          GoRoute(
            path: AppRoutes.doctorSettingsLinkedServices,
            redirect: (context, state) => AppRoutes.doctorSettings,
          ),
        ],
      ),

      // ─── Pharmacy shell (authenticated, role = pharmacy) ─────────────────────
      ShellRoute(
        builder: (context, state, child) => ShellLayout(
          role: AppConstants.rolePharmacy,
          child: child,
        ),
        routes: [
          GoRoute(
            path: AppRoutes.pharmacyDashboard,
            builder: (context, state) => const PharmacyDashboardPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacyPrescriptions,
            pageBuilder: (context, state) => _scriptsPage(null),
          ),
          GoRoute(
            path: AppRoutes.pharmacyPrescriptionDetail,
            pageBuilder: (context, state) =>
                _scriptsPage(state.pathParameters['prescriptionId']),
          ),
          GoRoute(
            path: AppRoutes.pharmacyOrders,
            pageBuilder: (context, state) => _ordersPage(null),
          ),
          GoRoute(
            path: AppRoutes.pharmacyOrderDetail,
            pageBuilder: (context, state) =>
                _ordersPage(state.pathParameters['orderId']),
          ),
          // The bell's page. It was built but never routed, so the bell led
          // nowhere until 2026-12-08.
          GoRoute(
            path: AppRoutes.pharmacyNotifications,
            builder: (context, state) => const PharmacyNotificationsPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacyInventory,
            builder: (context, state) => const InventoryPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacyDispensingQueue,
            builder: (context, state) => const DispensingQueuePage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacyPatients,
            builder: (context, state) => const PharmacyPatientsPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacyBilling,
            builder: (context, state) => const PharmacyBillingPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacyReports,
            builder: (context, state) => const PharmacyReportsPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacySettings,
            builder: (context, state) => const PharmacySettingsPage(),
          ),
          // Linked Services was a placeholder with nothing to link, and is
          // gone from settings. Its old address leads to the settings home.
          GoRoute(
            path: AppRoutes.pharmacySettingsLinkedServices,
            redirect: (context, state) => AppRoutes.pharmacySettings,
          ),
          // Recovered as route names but never registered, so every link
          // to them from the settings sidebar went nowhere.
          GoRoute(
            path: AppRoutes.pharmacySettingsPersonalInfo,
            builder: (context, state) => const PharmacyPersonalInfoPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacySettingsPharmacyDetails,
            builder: (context, state) => const PharmacyDetailsPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacySettingsProfessional,
            builder: (context, state) => const PharmacyProfessionalPage(),
          ),
          // The Notification Centre was a page of invented sample rows, and
          // never routed. It is the inbox now; the old address still leads
          // there.
          GoRoute(
            path: AppRoutes.pharmacySettingsNotificationCenter,
            redirect: (context, state) => AppRoutes.pharmacyNotifications,
          ),
          // Linked from Settings and its sidebar, but never registered.
          GoRoute(
            path: AppRoutes.pharmacySettingsNotifications,
            builder: (context, state) =>
                const PharmacyNotificationSettingsPage(),
          ),
          GoRoute(
            path: AppRoutes.pharmacySettingsProfile,
            builder: (context, state) => const PharmacyProfilePage(),
          ),
        ],
      ),
    ],
  );
}

/// Route guard: keeps signed-out users out of the app shells, and signed-in
/// users out of the login and registration pages.
///
/// Returns null to allow the requested location, or a path to redirect to.
String? _guard(Store<AppState> store, GoRouterState state) {
  final auth = store.state.authState;
  final location = state.matchedLocation;

  final isDoctorArea = location.startsWith('/doctor');
  final isPharmacyArea = location.startsWith('/pharmacy');
  final isProtected = isDoctorArea || isPharmacyArea;

  // While the stored session is still being read, let the request through.
  // This listenable fires again once the restore finishes, and the guard runs
  // a second time with the real answer — so a refresh on /doctor/dashboard
  // does not bounce a signed-in doctor to the login page.
  if (auth.isRestoring) return null;

  if (isProtected && !auth.isAuthenticated) return AppRoutes.login;

  if (auth.isAuthenticated) {
    final home = auth.role == AppConstants.roleDoctor
        ? AppRoutes.doctorDashboard
        : AppRoutes.pharmacyDashboard;

    // Already signed in — skip the auth pages.
    const authPages = {
      AppRoutes.login,
      AppRoutes.register,
      AppRoutes.registerStep2,
      AppRoutes.splash,
    };
    if (authPages.contains(location)) return home;

    // Signed in with the wrong role for this area.
    if (isDoctorArea && auth.role != AppConstants.roleDoctor) return home;
    if (isPharmacyArea && auth.role != AppConstants.rolePharmacy) return home;
  }

  return null;
}

/// Bridges the Redux [Store] to GoRouter's [Listenable] based refresh.
///
/// Notifies only when the fields the guard actually reads change, so routing
/// is not re-evaluated on every unrelated dispatch.
class _AuthChangeNotifier extends ChangeNotifier {
  _AuthChangeNotifier(Store<AppState> store) {
    var last = _snapshot(store);
    _unsubscribe = store.onChange.listen((_) {
      final next = _snapshot(store);
      if (next != last) {
        last = next;
        notifyListeners();
      }
    }).cancel;
  }

  late final Future<void> Function() _unsubscribe;

  static String _snapshot(Store<AppState> store) {
    final a = store.state.authState;
    return '${a.isAuthenticated}|${a.role}|${a.isRestoring}';
  }

  @override
  void dispose() {
    _unsubscribe();
    super.dispose();
  }
}
