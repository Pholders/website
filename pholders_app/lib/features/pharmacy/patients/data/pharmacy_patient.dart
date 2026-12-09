import '../../../../app/app_state.dart';
import '../../orders/data/models/pharmacy_order.dart';
import '../../prescriptions/data/pharmacy_script.dart';

/// Someone this pharmacy has served or is serving: a patient who sent it a
/// script or an order.
///
/// The backend has no list of a pharmacy's patients, so this is gathered
/// from what the app already loads: the scripts claimed here and the orders
/// placed here, put together by email, phone or name.
class PharmacyPatient {
  const PharmacyPatient({
    required this.key,
    required this.name,
    this.email,
    this.phone,
    this.scripts = const [],
    this.orders = const [],
  });

  /// What joins a patient's scripts and orders: email, phone or name.
  final String key;
  final String name;
  final String? email;
  final String? phone;

  /// Newest first.
  final List<PharmacyScript> scripts;

  /// Orders with no claimed script among [scripts] (an order whose script
  /// is in the list is reached through it). Newest first.
  final List<PharmacyOrder> orders;

  /// Every order of theirs, through a script or on its own.
  Iterable<PharmacyOrder> get allOrders => [
        for (final s in scripts)
          if (s.order != null) s.order!,
        ...orders,
      ];

  /// Orders still under way.
  int get openOrders => allOrders.where((o) => o.isOpen).length;

  /// Scripts claimed here that are not yet dispensed or closed.
  int get awaiting => scripts
      .where((s) =>
          s.stage != ScriptStage.dispensed && s.stage != ScriptStage.closed)
      .length;

  int get dispensed =>
      scripts.where((s) => s.stage == ScriptStage.dispensed).length;

  /// When this pharmacy last heard from or did something for them.
  DateTime? get lastActivity {
    DateTime? latest;
    void consider(DateTime? at) {
      if (at != null && (latest == null || at.isAfter(latest!))) latest = at;
    }

    for (final s in scripts) {
      consider(s.script.claimedAt);
      consider(s.script.dispensedAt);
    }
    for (final o in allOrders) {
      consider(o.updatedAt ?? o.createdAt);
    }
    return latest;
  }

  /// Their newest script, to open from the list.
  PharmacyScript? get latestScript => scripts.isEmpty ? null : scripts.first;

  /// Their newest order with no script in the list.
  PharmacyOrder? get latestOrder => orders.isEmpty ? null : orders.first;

  /// Where their newest script is, or null with none.
  ScriptStage? get latestStage => latestScript?.stage;
}

String? _clean(String? value) {
  final v = value?.trim();
  return v == null || v.isEmpty ? null : v;
}

String _keyFor({String? email, String? phone, required String name}) {
  final e = _clean(email)?.toLowerCase();
  if (e != null) return 'email:$e';
  final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
  if (digits.isNotEmpty) return 'phone:$digits';
  return 'name:${name.trim().toLowerCase()}';
}

/// Everyone this pharmacy has a script or an order for, most recently
/// active first.
List<PharmacyPatient> pharmacyPatients(AppState state) {
  final scripts = pharmacyScripts(state);
  final byKey = <String, _Builder>{};
  // Names a key was seen under, so an order (which has no email) finds the
  // patient its script's email already named.
  final keyByName = <String, String>{};
  final keyByPhone = <String, String>{};

  _Builder builderFor(
      {required String name, String? email, String? phone}) {
    final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
    final lowerName = name.trim().toLowerCase();
    final key = (_clean(email) == null
            ? (digits.isNotEmpty ? keyByPhone[digits] : null) ??
                keyByName[lowerName]
            : null) ??
        _keyFor(email: email, phone: phone, name: name);
    final builder = byKey.putIfAbsent(key, () => _Builder(key, name));
    builder.email ??= _clean(email);
    builder.phone ??= _clean(phone);
    keyByName.putIfAbsent(lowerName, () => key);
    if (digits.isNotEmpty) keyByPhone.putIfAbsent(digits, () => key);
    return builder;
  }

  final orderIdsInScripts = <int>{};
  for (final s in scripts) {
    builderFor(
      name: s.script.patientName,
      email: s.script.patientEmail,
      phone: s.script.patientPhone,
    ).scripts.add(s);
    if (s.order != null) orderIdsInScripts.add(s.order!.id);
  }
  final orders = [...state.pharmacyOrdersState.orders]..sort((a, b) =>
      (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  for (final o in orders) {
    if (orderIdsInScripts.contains(o.id)) continue;
    builderFor(name: o.patientName ?? 'Unknown patient', phone: o.patientPhone)
        .orders
        .add(o);
  }

  final patients = [for (final b in byKey.values) b.build()];
  patients.sort((a, b) => (b.lastActivity ?? DateTime(0))
      .compareTo(a.lastActivity ?? DateTime(0)));
  return patients;
}

class _Builder {
  _Builder(this.key, this.name);
  final String key;
  final String name;
  String? email;
  String? phone;
  final scripts = <PharmacyScript>[];
  final orders = <PharmacyOrder>[];

  PharmacyPatient build() => PharmacyPatient(
        key: key,
        name: name,
        email: email,
        phone: phone,
        scripts: scripts,
        orders: orders,
      );
}
