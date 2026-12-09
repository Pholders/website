import '../../../../core/network/api_client.dart';
import '../../../doctor/notifications/data/doctor_notifications_repository.dart';

/// The kinds of notification a pharmacy can switch off: the server's key,
/// the label, and what it covers.
const pharmacyNotificationKinds = <(String, String, String)>[
  (
    'newOrders',
    'New orders',
    'A patient sends an order for you to accept or decline',
  ),
  (
    'orderCancellations',
    'Order cancellations',
    'A patient cancels an order you have',
  ),
  (
    'claimRequests',
    'Claim requests',
    'A patient asks you to dispense a prescription',
  ),
  (
    'complianceAlerts',
    'Compliance alerts',
    'Your compliance score changes, or your account is suspended',
  ),
];

/// The signed-in pharmacy's notifications, from /users/pharmacy/notifications:
/// orders, claim requests and compliance alerts. Same shape as the doctor's
/// inbox, so it is that repository at the pharmacy's address, registered as
/// its own type so each role's bell counts its own.
class PharmacyNotificationsRepository extends DoctorNotificationsRepository {
  PharmacyNotificationsRepository(this._client)
      : super(_client, path: '/users/pharmacy/notifications');

  final ApiClient _client;

  /// Which kinds the pharmacy gets, by [pharmacyNotificationKinds] key.
  Future<Map<String, bool>> fetchSettings() async =>
      _preferences(await _client.get('$path/settings'));

  /// Saves [changes]; kinds left out keep their value. Gives back all four
  /// as the server now has them.
  Future<Map<String, bool>> saveSettings(Map<String, bool> changes) async =>
      _preferences(await _client.put('$path/settings', body: changes));

  static Map<String, bool> _preferences(Map<String, dynamic> data) {
    final prefs = data['notificationPreferences'];
    return {
      for (final (key, _, _) in pharmacyNotificationKinds)
        // A kind the server leaves out is on, as it is by default.
        key: prefs is Map ? prefs[key] != false : true,
    };
  }
}
