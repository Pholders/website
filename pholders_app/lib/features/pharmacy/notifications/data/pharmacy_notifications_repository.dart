import '../../../../core/network/api_client.dart';
import '../../../doctor/notifications/data/doctor_notifications_repository.dart';

/// The signed-in pharmacy's notifications, from /users/pharmacy/notifications:
/// new orders and cancelled ones. Same shape as the doctor's inbox, so it is
/// that repository at the pharmacy's address, registered as its own type so
/// each role's bell counts its own.
class PharmacyNotificationsRepository extends DoctorNotificationsRepository {
  PharmacyNotificationsRepository(ApiClient api)
      : super(api, path: '/users/pharmacy/notifications');
}
