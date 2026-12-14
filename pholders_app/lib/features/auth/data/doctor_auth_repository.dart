import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/models/location_outcome.dart';
import 'models/doctor.dart';
import 'models/doctor_activity.dart';

/// The result of a successful doctor login: a JWT plus the signed-in doctor.
class DoctorSession {
  const DoctorSession({
    required this.token,
    required this.doctor,
    this.trustedDeviceToken,
  });

  final String token;
  final Doctor doctor;

  /// Given after a two-factor code: sent with later logins, it skips the code
  /// on this browser until midnight. Null for a plain password login.
  final String? trustedDeviceToken;
}

/// The password was right, but this doctor has two-factor sign-in on and
/// this browser has not entered a code today. A code has been emailed; finish
/// with [DoctorAuthRepository.verifyLoginCode].
///
/// Not an [ApiException]: the password was accepted, so the login must not
/// fall back to trying the pharmacy endpoint.
class TwoFactorRequired implements Exception {
  const TwoFactorRequired({required this.email});
  final String email;
}

/// All doctor authentication calls.
///
/// The endpoint contracts here were verified against the live API and the
/// backend controllers, NOT against `docs/api/roles/DOCTOR_ENDPOINTS.md`,
/// which is out of date in several places (see the notes on each method).
class DoctorAuthRepository {
  const DoctorAuthRepository(this._api);

  final ApiClient _api;

  /// Registers a new doctor.
  ///
  /// Every parameter is required by the backend — it rejects the request with
  /// a 400 listing all of them if any is missing.
  ///
  /// [clinicAddress] is the street address, saved as typed. The backend
  /// places it roughly on the map, at its suburb or town; an address it
  /// cannot place never fails the signup.
  Future<Doctor> signup({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    required String password,
    required String hpcsaNumber,
    required String specialization,
    required int experience,
    required String clinicName,
    required String city,
    required String province,
    required String clinicAddress,
  }) async {
    final data = await _api.post(
      '/users/doctor/signup',
      body: {
        'first_name': firstName,
        'last_name': lastName,
        'email': email,
        'phone': phone,
        'password': password,
        'hpcsa_number': hpcsaNumber,
        'specialization': specialization,
        'experience': experience,
        'clinic_name': clinicName,
        'city': city,
        'province': province,
        'clinic_address': clinicAddress,
      },
    );

    final doctor = data['doctor'];
    if (doctor is! Map<String, dynamic>) {
      throw const ApiException(
        message: 'Registration succeeded but the server returned no profile.',
        kind: ApiErrorKind.badResponse,
      );
    }
    return Doctor.fromJson(doctor);
  }

  /// Signs a doctor in and returns their session.
  ///
  /// Despite what the API docs claim, this endpoint does **not** issue an OTP
  /// challenge — it returns the JWT directly in `data.token`. There is no
  /// second step, and email verification is not enforced at login.
  ///
  /// With two-factor sign-in on, the server answers `requiresOtp` instead of
  /// a token unless [trustedDeviceToken] shows this browser entered a code
  /// today; that is thrown as [TwoFactorRequired].
  Future<DoctorSession> login({
    required String email,
    required String password,
    String? trustedDeviceToken,
  }) async {
    final data = await _api.post(
      '/users/doctor/login',
      body: {
        'email': email,
        'password': password,
        if (trustedDeviceToken != null) 'trusted_device_token': trustedDeviceToken,
      },
    );

    if (data['requiresOtp'] == true) {
      throw TwoFactorRequired(email: '${data['email'] ?? email}');
    }
    return _sessionFrom(data);
  }

  /// Finishes a two-factor sign-in with the emailed code.
  Future<DoctorSession> verifyLoginCode({
    required String email,
    required String code,
  }) async {
    final data = await _api.post(
      '/users/doctor/verify-otp',
      body: {'email': email, 'otp_code': code},
    );
    return _sessionFrom(data);
  }

  DoctorSession _sessionFrom(Map<String, dynamic> data) {
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException(
        message: 'Sign in succeeded but the server returned no token.',
        kind: ApiErrorKind.badResponse,
      );
    }

    final trusted = data['trustedDeviceToken'];
    return DoctorSession(
      token: token,
      doctor: Doctor.fromJson(data),
      trustedDeviceToken: trusted is String && trusted.isNotEmpty ? trusted : null,
    );
  }

  /// Activates an account with the OTP emailed after signup.
  ///
  /// The field is `otp_code`, not `otp` as the docs state, and it is keyed by
  /// email rather than by a session id.
  Future<void> verifyEmail({
    required String email,
    required String otpCode,
  }) async {
    await _api.post(
      '/users/doctor/verify-email',
      body: {'email': email, 'otp_code': otpCode},
    );
  }

  /// Requests a fresh activation code, returning it when the backend hands it
  /// back rather than emailing it.
  ///
  /// Rate-limited to one code per 60 seconds (429 otherwise). The response is
  /// deliberately generic — it does not reveal whether the account exists.
  ///
  /// While the server runs with `NODE_ENV=development` it includes the code in
  /// the response as `data.verification_code`; in production that field is
  /// absent and the code only arrives by email.
  Future<String?> resendVerification({required String email}) async {
    final data = await _api.post(
      '/users/doctor/resend-verification',
      body: {'email': email},
    );
    final code = data['verification_code'];
    return code is String && code.isNotEmpty ? code : null;
  }

  /// Fetches the full profile of the signed-in doctor.
  Future<Doctor> fetchProfile() async {
    final data = await _api.get('/users/doctor/profile');
    return Doctor.fromJson(data);
  }

  /// Updates the signed-in doctor's profile.
  ///
  /// The endpoint is a passthrough that strips `id`, `email`, `hpcsa_number`,
  /// `password_hash` and `created_at` before writing, so email and HPCSA
  /// number cannot be changed here however they are sent.
  ///
  /// Only non-null values are sent, so a partial edit does not blank the
  /// fields it left alone.
  /// The medical aid schemes a doctor can say they accept.
  ///
  /// Comes from a catalogue rather than free text so that a patient's own
  /// scheme — which is free text — can be matched against it.
  Future<List<MedicalAidScheme>> fetchMedicalAidCatalogue() async {
    final data = await _api.get('/users/medical-aids');
    final list = data['schemes'];
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(MedicalAidScheme.fromJson)
        .toList();
  }

  /// Replaces the signed-in doctor's profile photo.
  ///
  /// `PUT /users/doctor/profile/image`, multipart, field `image`. The server
  /// accepts JPEG, PNG and WEBP up to 5MB and answers with the URL the image
  /// is now served from; it also deletes whatever image it replaced.
  ///
  /// [contentType] has to be a real image type: Dio defaults a multipart part
  /// to `application/octet-stream`, which the server rejects out of hand.
  Future<String> uploadProfileImage({
    required Uint8List bytes,
    required String filename,
    required String contentType,
  }) async {
    final slash = contentType.indexOf('/');
    final media = slash > 0
        ? DioMediaType(
            contentType.substring(0, slash), contentType.substring(slash + 1))
        : DioMediaType('image', 'jpeg');

    final form = FormData.fromMap({
      'image': MultipartFile.fromBytes(bytes,
          filename: filename, contentType: media),
    });

    final data = await _api.putMultipart(
      '/users/doctor/profile/image',
      formData: form,
    );

    final url = data['profile_image'];
    if (url is! String || url.isEmpty) {
      throw const ApiException(
        message:
            'The image was uploaded but the server did not say where it lives.',
        kind: ApiErrorKind.badResponse,
      );
    }
    return url;
  }

  /// Saves the fields given; null ones are left as they are. Sending any of
  /// [clinicAddress], [city] or [province] makes the backend place the
  /// practice on the map again, which the returned [LocationOutcome] reports,
  /// so send them only when they changed.
  Future<({Doctor doctor, LocationOutcome location})> updateProfile({
    String? firstName,
    String? lastName,
    String? phone,
    String? specialization,
    int? experience,
    String? clinicName,
    String? clinicAddress,
    String? city,
    String? province,
    String? zipCode,
    String? qualification,
    String? bio,
    double? consultationFee,
    List<int>? medicalAidIds,
    Map<String, List<String>>? availability,
    Map<String, bool>? notificationPreferences,
  }) async {
    final response = await _api.putEnvelope(
      '/users/doctor/profile',
      body: {
        if (firstName != null) 'first_name': firstName,
        if (lastName != null) 'last_name': lastName,
        if (phone != null) 'phone': phone,
        if (specialization != null) 'specialization': specialization,
        if (experience != null) 'experience': experience,
        if (clinicName != null) 'clinic_name': clinicName,
        if (clinicAddress != null) 'clinic_address': clinicAddress,
        if (city != null) 'city': city,
        if (province != null) 'province': province,
        if (zipCode != null) 'zip_code': zipCode,
        if (qualification != null) 'qualification': qualification,
        if (bio != null) 'bio': bio,
        if (consultationFee != null) 'consultation_fee': consultationFee,
        // An empty list is a real choice — "I accept none" — so this is sent
        // whenever it is non-null, unlike the fields above which are omitted
        // to avoid blanking what the doctor did not edit.
        if (medicalAidIds != null) 'medicalAids': medicalAidIds,
        // Sent whole: a day with an empty list means closed, which a merge
        // could never express.
        if (availability != null) 'availability': availability,
        if (notificationPreferences != null)
          'notification_preferences': notificationPreferences,
      },
    );
    return (
      doctor: Doctor.fromJson(response.data),
      location: LocationOutcome.fromResponse(response.body),
    );
  }

  /// Needs the current password. The server signs out every other device
  /// when it changes, and says how many.
  Future<int> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await _api.post(
      '/users/doctor/change-password',
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
    return int.tryParse('${data['otherDevicesSignedOut']}') ?? 0;
  }

  /// Starts turning on two-factor sign-in: emails the doctor a code.
  Future<void> startTwoFactor() => _api.post('/users/doctor/2fa/start');

  /// Turns two-factor sign-in on with the emailed code. Returns the
  /// "verified today" token for this browser, which the caller should keep.
  Future<String?> enableTwoFactor({required String code}) async {
    final data =
        await _api.post('/users/doctor/2fa/enable', body: {'code': code});
    final trusted = data['trustedDeviceToken'];
    return trusted is String && trusted.isNotEmpty ? trusted : null;
  }

  /// Turns two-factor sign-in off. Needs the current password.
  Future<void> disableTwoFactor({required String currentPassword}) =>
      _api.post('/users/doctor/2fa/disable',
          body: {'current_password': currentPassword});

  /// Emails a 6-digit password reset code to a doctor who is signed out.
  ///
  /// The answer is the same whether or not the email has a doctor account,
  /// so it returns the server's wording rather than a yes or no.
  Future<String> requestPasswordReset({required String email}) async {
    final data = await _api.post(
      '/users/doctor/forgot-password',
      body: {'email': email},
    );
    final message = data['message'];
    return message is String && message.isNotEmpty
        ? message
        : 'If a doctor account exists for this email, a reset code has been sent.';
  }

  /// Sets a new password using the emailed code. Every device is signed out.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    await _api.post(
      '/users/doctor/reset-password',
      body: {
        'email': email,
        'otp': code,
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      },
    );
  }

  /// Signs out one of the doctor's other devices.
  Future<void> revokeSession(String sessionId) =>
      _api.delete('/users/doctor/sessions/${Uri.encodeComponent(sessionId)}');

  /// Signs out every device but this one, and says how many.
  Future<int> revokeOtherSessions() async {
    final data = await _api.post('/users/doctor/sessions/revoke-others');
    return int.tryParse('${data['revoked']}') ?? 0;
  }

  /// Sends a message to Pholders support as a ticket.
  Future<void> contactSupport({
    required String email,
    required String firstName,
    required String lastName,
    required String subject,
    required String message,
  }) =>
      _api.post('/support/tickets', body: {
        'category': 'account',
        'email': email,
        'first_name': firstName,
        'last_name': lastName,
        'subject': subject,
        'message': message,
      });

  /// Lists the doctor's active sessions.
  Future<List<ActiveSession>> fetchSessions() async {
    final data = await _api.get('/users/doctor/sessions');
    final list = data['sessions'];
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ActiveSession.fromJson)
        .toList();
  }

  /// Lists recent security events on the doctor's account.
  Future<List<DoctorActivity>> fetchActivityLog() async {
    final data = await _api.get('/users/doctor/activity-log');
    final list = data['activities'];
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(DoctorActivity.fromJson)
        .toList();
  }

  /// Revokes the current session server-side. Safe to ignore failures — the
  /// client clears its own token regardless.
  Future<void> logout() async {
    await _api.post('/users/doctor/logout');
  }
}
