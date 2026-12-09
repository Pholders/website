import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pholders_app/app/app_reducer.dart';
import 'package:pholders_app/app/app_state.dart';
import 'package:pholders_app/core/auth/auth_middleware.dart';
import 'package:pholders_app/core/auth/auth_state.dart';
import 'package:pholders_app/core/auth/token_storage.dart';
import 'package:pholders_app/core/di/service_locator.dart';
import 'package:pholders_app/core/network/api_client.dart';
import 'package:pholders_app/core/realtime/realtime_gateway.dart';
import 'package:pholders_app/features/auth/data/doctor_auth_repository.dart';
import 'package:pholders_app/features/auth/data/models/doctor.dart';
import 'package:pholders_app/features/auth/data/pharmacy_auth_repository.dart';
import 'package:pholders_app/features/doctor/appointments/data/appointments_repository.dart';
import 'package:pholders_app/features/doctor/appointments/redux/appointments_middleware.dart';
import 'package:pholders_app/features/doctor/prescriptions/data/prescriptions_repository.dart';
import 'package:pholders_app/features/doctor/prescriptions/redux/prescriptions_middleware.dart';
import 'package:pholders_app/features/doctor/reviews/data/reviews_repository.dart';
import 'package:pholders_app/features/doctor/reviews/redux/reviews_middleware.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/data/dispensing_repository.dart';
import 'package:pholders_app/features/pharmacy/dispensing_queue/redux/dispensing_middleware.dart';
import 'package:pholders_app/features/pharmacy/orders/data/orders_repository.dart';
import 'package:pholders_app/features/pharmacy/orders/redux/orders_middleware.dart';
import 'package:pholders_app/shared/widgets/app_top_navbar.dart';
import 'package:pholders_app/core/routing/app_router.dart';
import 'package:pholders_app/shared/theme/app_theme.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:redux/redux.dart';

import 'mobile_layout_fixtures.dart';

/// Every page must fit every screen, small and big. Prince asked for the site
/// to open properly on mobile: pages were drawn for a desktop window, and on a
/// phone Rows ran off the right-hand edge and Flutter painted its
/// yellow-and-black overflow stripes over them.
///
/// This boots the whole app, signed in, over a fake server, opens every route
/// at two phone widths, both ends of the tablet range and a desktop, and fails
/// on any overflow, naming the page and the line.
const widths = [360.0, 390.0, 768.0, 1024.0, 1440.0];
const height = 780.0;

const publicRoutes = [
  '/get-started',
  '/features',
  '/about',
  '/services',
  '/how-it-works',
  '/contact',
  '/login',
  '/register',
  '/forgot-password',
  '/verify',
  '/prescriptions/qr/abc123',
];

const doctorRoutes = [
  '/doctor/dashboard',
  '/doctor/patients',
  '/doctor/patients/20',
  '/doctor/patients/20/medication',
  '/doctor/patients/20/medication/1',
  '/doctor/patients/20/prescriptions',
  '/doctor/patients/20/prescriptions/13',
  '/doctor/patients/20/appointments',
  '/doctor/patients/20/documents',
  '/doctor/patients/20/history',
  '/doctor/prescriptions',
  '/doctor/prescriptions/13',
  '/doctor/search-scripts',
  '/doctor/sick-notes',
  '/doctor/appointments',
  '/doctor/billing',
  '/doctor/information',
  '/doctor/notifications',
  '/doctor/settings',
  '/doctor/settings/profile',
  '/doctor/settings/professional',
  '/doctor/settings/practice',
  '/doctor/settings/fees',
  '/doctor/settings/notifications',
  '/doctor/settings/security',
  '/doctor/settings/devices',
  '/doctor/settings/login-activity',
  '/doctor/settings/linked-services',
  '/doctor/settings/preferences',
  '/doctor/settings/support-legal',
];

const pharmacyRoutes = [
  '/pharmacy/dashboard',
  '/pharmacy/prescriptions',
  '/pharmacy/prescriptions/13',
  '/pharmacy/orders',
  '/pharmacy/orders/1',
  '/pharmacy/inventory',
  '/pharmacy/dispensing-queue',
  '/pharmacy/patients',
  '/pharmacy/reports',
  '/pharmacy/billing',
  '/pharmacy/notifications',
  '/pharmacy/settings',
  '/pharmacy/settings/profile',
  '/pharmacy/settings/personal-info',
  '/pharmacy/settings/pharmacy-details',
  '/pharmacy/settings/professional',
  '/pharmacy/settings/notifications',
  '/pharmacy/settings/notifications/center',
  '/pharmacy/settings/linked-services',
];

/// Text from the fake server that must show on these pages, so a pass means
/// the rows were drawn and fitted, not that the page stayed empty.
const mustShow = {
  '/doctor/patients': 'Sipho Dlamini',
  '/doctor/prescriptions': 'RX-1792584626916',
  '/doctor/appointments': 'Persistent cough',
  '/doctor/billing': 'Nomvula Mthembu-Khumalo',
  '/doctor/notifications': 'New appointment booked',
  '/doctor/patients/20': 'Nomvula Mthembu-Khumalo',
  '/doctor/patients/20/medication': 'Amoxicillin and clavulanic acid',
  '/pharmacy/orders': 'Mthembu-Khumalo',
  '/pharmacy/inventory': 'Amoxicillin and clavulanic acid',
  '/pharmacy/dispensing-queue': 'Sipho Dlamini',
  '/doctor/dashboard': 'Sipho Dlamini',
  '/doctor/patients/20/documents': 'Chest X-ray report',
  '/doctor/patients/20/history': 'Reviewed chest X-ray',
  '/doctor/patients/20/prescriptions': 'RX-1792584626916',
  '/doctor/patients/20/appointments': 'Persistent cough',
  '/pharmacy/orders/1': 'Mthembu-Khumalo',
  '/pharmacy/prescriptions': 'Sipho Dlamini',
  '/pharmacy/prescriptions/13': 'Community-acquired pneumonia',
  '/pharmacy/dashboard': 'Sipho Dlamini',
  '/pharmacy/notifications': 'New order to review',
  // The Notification Centre is the inbox, at its old address too.
  '/pharmacy/settings/notifications/center': 'New order to review',
};

class _Session extends TokenStorage {
  const _Session(this.role) : super(const FlutterSecureStorage());
  final String? role;

  @override
  Future<String?> readToken() async => role == null ? null : 'test-token';
  @override
  Future<String?> readRole() async => role;
  @override
  Future<String?> readUserName() async => 'Thabo Nkosi';
  @override
  Future<void> clear() async {}
}

class _NoSocket extends RealtimeGateway {
  @override
  void connect(String token,
      {RealtimeOrderEventCallback? onOrderEvent,
      void Function(Map<String, dynamic> notification)? onNotification,
      void Function()? onReconnect}) {}
}

/// Answers every request from [mobileFixtures]; anything it does not know is
/// an empty success, so a page shows its empty state rather than an error.
class _Server implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = fixtureFor(options.method, options.uri.path) ??
        {'success': true, 'data': <String, Object?>{}};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

const _doctor = Doctor(
  id: 17,
  firstName: 'Thabo',
  lastName: 'Nkosi',
  email: 'thabo.nkosi@example.com',
  specialization: 'General Practitioner',
  clinicName: 'Sandton Family Clinic',
  city: 'Sandton',
  consultationFee: 450,
  emailVerified: true,
);

Future<GoRouter> _boot(WidgetTester tester, String? role) async {
  sl.allowReassignment = true;
  await sl.reset();
  sl.allowReassignment = true;
  await setupServiceLocator();
  final session = _Session(role);
  // Two clients, as in the app: ApiClient sets its own base URL on its Dio,
  // and the older order screens use another with the /api/ base.
  final dio = Dio()..httpClientAdapter = _Server();
  final legacy = Dio(BaseOptions(baseUrl: 'https://test.example/api/'))
    ..httpClientAdapter = _Server();
  sl.registerSingleton<TokenStorage>(session);
  sl.registerSingleton<ApiClient>(ApiClient(tokenStorage: session, dio: dio));
  sl.registerSingleton<Dio>(legacy);
  sl.registerSingleton<RealtimeGateway>(_NoSocket());

  final store = Store<AppState>(
    appReducer,
    initialState: AppState(
      appointmentsState: AppState.initial().appointmentsState,
      prescriptionsState: AppState.initial().prescriptionsState,
      reviewsState: AppState.initial().reviewsState,
      dispensingState: AppState.initial().dispensingState,
      pharmacyOrdersState: AppState.initial().pharmacyOrdersState,
      authState: AuthState(
        token: role == null ? null : 'test-token',
        role: role,
        userName: 'Thabo Nkosi',
        doctor: role == 'doctor' ? _doctor : null,
        isRestoring: false,
        isEmailVerified: true,
      ),
    ),
    middleware: [
      ...createAuthMiddleware(
        doctorAuth: sl<DoctorAuthRepository>(),
        pharmacyAuth: sl<PharmacyAuthRepository>(),
        tokenStorage: session,
      ),
      ...createAppointmentsMiddleware(repository: sl<AppointmentsRepository>()),
      ...createPrescriptionsMiddleware(
          repository: sl<PrescriptionsRepository>()),
      ...createReviewsMiddleware(repository: sl<ReviewsRepository>()),
      ...createDispensingMiddleware(
          repository: sl<DispensingRepository>(),
          orders: sl<OrdersRepository>()),
      ...createPharmacyOrdersMiddleware(repository: sl<OrdersRepository>()),
    ],
  );
  sl.registerSingleton<Store<AppState>>(store);

  // The app as main.dart builds it, less the browser-only URL strategy.
  final router = createRouter(store);
  await tester.pumpWidget(StoreProvider<AppState>(
    store: store,
    child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
  ));
  await _settle(tester);
  return router;
}

/// Long enough for the fake server to answer and lists to fill. Spinners
/// never settle, so this pumps a fixed time rather than pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _check(
    WidgetTester tester, String? role, List<String> routes) async {
  final problems = <String>[];
  for (final width in widths) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    final router = await _boot(tester, role);

    for (final route in routes) {
      final previous = FlutterError.onError;
      final seen = <String>{};
      FlutterError.onError = (details) {
        final text = details.toString();
        final where =
            RegExp(r'(lib/[\w/]+\.dart:\d+:\d+)').firstMatch(text)?.group(1) ??
                '?';
        final what = details.exceptionAsString().split('\n').first;
        if (seen.add('$what $where')) {
          problems.add('${width.toInt()}px $route — $what — $where');
        }
      };
      try {
        router.go(route);
        await _settle(tester);
      } finally {
        FlutterError.onError = previous;
      }
      final shown = mustShow[route];
      if (shown != null &&
          find.textContaining(shown, findRichText: true).evaluate().isEmpty) {
        problems.add('${width.toInt()}px $route — never showed "$shown": '
            'the fake data did not reach the page');
      }
      final misplaced = _bellOffEdge(tester, width);
      if (misplaced != null) {
        problems.add('${width.toInt()}px $route — $misplaced');
      }
    }
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  }
  tester.view.reset();
  expect(problems, isEmpty, reason: '\n${problems.join('\n')}\n');
}

/// The top bar's bell belongs at its right margin: 63px on a desktop, in
/// line with the pages' top-right buttons, and 12px on a phone, plus the bell's own 8px of padding. A Flexible title
/// beside a Spacer once left it in the middle of the bar. Returns what is
/// wrong, or null.
String? _bellOffEdge(WidgetTester tester, double width) {
  final bar = find.byType(AppTopNavbar);
  final bell = find.descendant(
    of: bar,
    matching: find.byWidgetPredicate((w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName == 'assets/bell-icon.png'),
  );
  if (bar.evaluate().isEmpty || bell.evaluate().isEmpty) return null;
  // The doctor's desktop view is scaled to the window: measure in the bar's
  // own pixels.
  final scale = (tester.getTopRight(bar).dx - tester.getTopLeft(bar).dx) /
      tester.getSize(bar).width;
  final gap = (tester.getTopRight(bar).dx - tester.getTopRight(bell).dx) / scale;
  final want = (width < 768 ? 12 : 63) + 8;
  if ((gap - want).abs() <= 1) return null;
  return 'the bell is ${gap.round()}px from the right edge of the top bar, '
      'not $want';
}

/// Tests draw every character as a full square, about twice as wide as real
/// text, which would flag rows that fit on a phone. The app names Inter, Sora
/// and SF Pro but ships none of them, so a browser falls back to Roboto: load
/// the Flutter SDK's Roboto under those names, and measure what users see.
Future<void> _loadRealFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  final roboto = dir
      .listSync()
      .whereType<File>()
      .where((f) => RegExp(r'roboto-\w+\.ttf$').hasMatch(f.path.toLowerCase()))
      .toList();
  for (final family in ['Inter', 'Sora', 'SF Pro', 'Roboto']) {
    final loader = FontLoader(family);
    for (final file in roboto) {
      loader
          .addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadRealFonts);

  testWidgets('public pages fit phones, tablets and desktops', (tester) async {
    await _check(tester, null, publicRoutes);
  });

  testWidgets("the doctor's pages fit phones, tablets and desktops",
      (tester) async {
    await _check(tester, 'doctor', doctorRoutes);
  });

  testWidgets("the pharmacy's pages fit phones, tablets and desktops",
      (tester) async {
    await _check(tester, 'pharmacy', pharmacyRoutes);
  });
}
