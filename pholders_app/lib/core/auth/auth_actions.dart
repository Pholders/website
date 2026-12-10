/// Redux Actions for the authentication slice.
///
/// Naming convention: <Verb><Noun>Action
/// All actions are plain Dart objects — no logic inside them.
library;

import 'dart:async';
import 'dart:typed_data';

import '../../features/auth/data/models/doctor.dart';
import '../../shared/models/location_outcome.dart';

/// Dispatched once at startup so the middleware can restore a stored session.
class AppStartedAction {
  const AppStartedAction();
}

/// Dispatched when the user submits the login form.
class LoginRequestAction {
  const LoginRequestAction({
    required this.email,
    required this.password,
    this.role,
    this.rememberMe,
  });
  final String email;
  final String password;

  /// True keeps this email and password once they work; false forgets any
  /// that were kept. Null, as from anywhere but the login form, leaves them.
  final bool? rememberMe;

  /// Which login endpoint to use — 'doctor' or 'pharmacy'. Null lets the
  /// middleware work it out: doctor first, then pharmacy if the doctor
  /// endpoint rejects the credentials.
  final String? role;
}

/// Dispatched by the middleware when the REST API returns a successful login.
class LoginSuccessAction {
  const LoginSuccessAction({
    required this.token,
    required this.role,
    required this.userName,
    this.doctor,
  });
  final String token;
  final String role;
  final String userName;

  /// The signed-in doctor's profile. Null for other roles.
  final Doctor? doctor;
}

/// Dispatched by the middleware when the login REST API call fails.
class LoginFailureAction {
  const LoginFailureAction({required this.errorMessage});
  final String errorMessage;
}

/// The password was right but two-factor sign-in needs the emailed code.
/// The login form switches to its code step.
class LoginCodeRequiredAction {
  const LoginCodeRequiredAction({required this.email});
  final String email;
}

/// Dispatched when the doctor submits the emailed sign-in code.
class VerifyLoginCodeAction {
  const VerifyLoginCodeAction({
    required this.email,
    required this.code,
    this.rememberMe,
  });
  final String email;
  final String code;
  final bool? rememberMe;
}

/// Leaves the code step and goes back to the email and password.
class CancelLoginCodeAction {
  const CancelLoginCodeAction();
}

/// Dispatched when the app signs a doctor out after 30 minutes without use.
/// Behaves like [LogoutAction], and the login page says why.
class InactivityLogoutAction extends LogoutAction {
  const InactivityLogoutAction();
}

/// Dispatched when the user taps logout.
class LogoutAction {
  const LogoutAction();
}

/// Dispatched by the middleware once signing out has finished, the server
/// session included (or that call has failed). The splash screen covers the
/// time in between.
class LogoutCompletedAction {
  const LogoutCompletedAction();
}

/// Dispatched when a stored token is loaded from secure storage on app start.
class RestoreSessionAction {
  const RestoreSessionAction({
    required this.token,
    required this.role,
    required this.userName,
  });
  final String token;
  final String role;
  final String userName;
}

/// Dispatched when no stored session was found at startup, so the router can
/// stop waiting and let the user through to the public pages.
class NoStoredSessionAction {
  const NoStoredSessionAction();
}

/// Dispatched when the token refresh REST API call fails (session expired).
class SessionExpiredAction {
  const SessionExpiredAction();
}

/// Dispatched when a fresh doctor profile arrives from `GET /doctor/profile`.
class DoctorProfileLoadedAction {
  const DoctorProfileLoadedAction({required this.doctor});
  final Doctor doctor;
}

/// Dispatched when the doctor registration form is submitted.
class DoctorSignupRequestAction {
  const DoctorSignupRequestAction({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.password,
    required this.hpcsaNumber,
    required this.specialization,
    required this.experience,
    required this.clinicName,
    required this.city,
    required this.province,
    required this.clinicAddress,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String password;
  final String hpcsaNumber;
  final String specialization;
  final int experience;
  final String clinicName;
  final String city;
  final String province;
  final String clinicAddress;
}

/// Dispatched when registration succeeds. The account is created and active;
/// the user still needs to sign in.
class DoctorSignupSuccessAction {
  const DoctorSignupSuccessAction({required this.email});
  final String email;
}

/// Dispatched when registration fails.
class DoctorSignupFailureAction {
  const DoctorSignupFailureAction({required this.errorMessage});
  final String errorMessage;
}

/// Dispatched when a pharmacy submits the signup form.
///
/// Every field is required by the backend, which also checks the password's
/// strength. The fields follow controllers/pharmacyController.js; the
/// Swagger docs (name/email/password) are out of date.
class PharmacySignupRequestAction {
  const PharmacySignupRequestAction({
    required this.pharmacyName,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.password,
    required this.licenseNumber,
    required this.city,
    required this.province,
    required this.address,
  });

  final String pharmacyName;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String password;
  final String licenseNumber;
  final String city;
  final String province;

  /// The pharmacy's street address, saved as typed.
  final String address;
}

/// Dispatched when a pharmacy's registration succeeds. The account waits on
/// the code the backend has emailed.
class PharmacySignupSuccessAction {
  const PharmacySignupSuccessAction({required this.email, this.devCode});
  final String email;

  /// The code itself, when the backend hands it back instead of emailing it.
  final String? devCode;
}

/// Dispatched when the registration form is opened, so a previous run's
/// result does not immediately bounce the user to the verification screen.
class ResetSignupAction {
  const ResetSignupAction();
}

/// Dispatched to ask the backend to email a fresh activation code.
class RequestVerificationOtpAction {
  const RequestVerificationOtpAction({required this.email});
  final String email;
}

/// Dispatched once the activation code has been requested.
class VerificationOtpSentAction {
  const VerificationOtpSentAction({required this.email, this.devCode});
  final String email;

  /// The code itself, when the backend hands it back instead of emailing it.
  /// Only happens while the server runs with NODE_ENV=development.
  final String? devCode;
}

/// Dispatched when requesting an activation code fails.
class VerificationOtpFailedAction {
  const VerificationOtpFailedAction({required this.errorMessage});
  final String errorMessage;
}

/// Dispatched when the user submits the six-digit activation code.
class VerifyEmailRequestAction {
  const VerifyEmailRequestAction({required this.email, required this.otpCode});
  final String email;
  final String otpCode;
}

/// Dispatched once the account has been activated.
class VerifyEmailSuccessAction {
  const VerifyEmailSuccessAction();
}

/// Dispatched when the activation code is rejected.
class VerifyEmailFailureAction {
  const VerifyEmailFailureAction({required this.errorMessage});
  final String errorMessage;
}

/// Dispatched when the doctor saves changes to their profile.
///
/// Only the fields being changed are carried; the repository omits nulls so a
/// partial edit does not blank anything else.
/// Dispatched to load the medical aid catalogue the picker offers.
class LoadMedicalAidCatalogueAction {
  const LoadMedicalAidCatalogueAction();
}

/// Dispatched when the catalogue arrives.
class MedicalAidCatalogueLoadedAction {
  const MedicalAidCatalogueLoadedAction({required this.schemes});
  final List<MedicalAidScheme> schemes;
}

class UpdateDoctorProfileAction {
  const UpdateDoctorProfileAction({
    this.firstName,
    this.lastName,
    this.phone,
    this.specialization,
    this.experience,
    this.clinicName,
    this.clinicAddress,
    this.city,
    this.province,
    this.zipCode,
    this.qualification,
    this.bio,
    this.consultationFee,
    this.medicalAidIds,
    this.availability,
    this.notificationPreferences,
    this.result,
  });

  final String? firstName;
  final String? lastName;
  final String? phone;
  final String? specialization;
  final int? experience;
  final String? clinicName;
  final String? clinicAddress;
  final String? city;
  final String? province;
  final String? zipCode;

  /// e.g. "MBChB (UCT)". Shown with the doctor's name.
  final String? qualification;

  /// The About text patients read on the doctor's page in the app.
  final String? bio;

  /// The doctor's consultation fee. Booking copies this onto the appointment,
  /// and fails outright when it is null.
  final double? consultationFee;

  /// Catalogue ids of the schemes this doctor accepts. An empty list clears
  /// them, so null means "leave as they are" and `[]` means "none".
  final List<int>? medicalAidIds;

  /// Consulting windows per weekday. A day with an empty list is closed, so
  /// this is sent whole rather than merged.
  final Map<String, List<String>>? availability;

  /// Which notification kinds the doctor wants, sent whole.
  final Map<String, bool>? notificationPreferences;

  /// Completes once the profile is saved, with what became of its place on
  /// the map, or with the error if it was not saved.
  final Completer<LocationOutcome>? result;
}

/// Dispatched when a profile save fails.
class UpdateDoctorProfileFailedAction {
  const UpdateDoctorProfileFailedAction({required this.errorMessage});
  final String errorMessage;
}

/// Replaces the signed-in doctor's profile photo.
///
/// The bytes are carried rather than a path because this runs on the web,
/// where a picked file has no filesystem path to re-read.
class UploadDoctorProfileImageAction {
  const UploadDoctorProfileImageAction({
    required this.bytes,
    required this.filename,
    required this.contentType,
    this.result,
  });

  final Uint8List bytes;
  final String filename;

  /// A real image type — the server refuses `application/octet-stream`.
  final String contentType;

  /// Completes once the new photo is stored, or with the error if it is not,
  /// so the screen can confirm it (SRS BR-040).
  final Completer<void>? result;
}

class UploadDoctorProfileImageFailedAction {
  const UploadDoctorProfileImageFailedAction({required this.errorMessage});
  final String errorMessage;
}
