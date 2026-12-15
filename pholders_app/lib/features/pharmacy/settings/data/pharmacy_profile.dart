import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/secure_url.dart';
import '../../../../shared/models/location_outcome.dart';

/// The pharmacy's own record, as `/users/pharmacy/profile` returns it.
///
/// Kept as the raw map: each settings page reads and writes a few of its
/// columns, and anything a page does not touch goes back unchanged.
class PharmacyProfile {
  const PharmacyProfile(this.fields);

  final Map<String, dynamic> fields;

  String text(String key) {
    final value = fields[key];
    if (value == null) return '';
    return value.toString();
  }

  bool flag(String key) => fields[key] == true;

  /// The pharmacy's logo, or null when it has none. A stored http:// address
  /// is asked for over https, which is all an https page will load.
  String? get logoUrl {
    final url = secureImageUrl(text('profile_image'));
    return url == null || url.isEmpty ? null : url;
  }

  /// This record with its logo set to [url], or cleared when it is null.
  PharmacyProfile withLogo(String? url) =>
      PharmacyProfile({...fields, 'profile_image': url});

  /// `{monday: ["08:00-18:00"], ..., sunday: []}`. An empty day is closed.
  Map<String, List<String>> get operatingHours {
    final raw = fields['operating_hours'];
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        entry.key.toString(): entry.value is List
            ? (entry.value as List).map((e) => e.toString()).toList()
            : const <String>[],
    };
  }
}

/// Reads and saves the signed-in pharmacy's profile.
class PharmacyProfileRepository {
  PharmacyProfileRepository(this._api);

  final ApiClient _api;

  /// The profile as last read or saved, null until then. The sidebar shows
  /// the logo and name from it, so a new logo appears there at once.
  final ValueNotifier<PharmacyProfile?> current = ValueNotifier(null);

  Future<PharmacyProfile> fetch() async {
    final profile = PharmacyProfile(await _api.get('/users/pharmacy/profile'));
    current.value = profile;
    return profile;
  }

  /// Sends only [changes]; the server keeps every other column as it was.
  /// Saves [changes] and gives back the saved record. Sending `address`,
  /// `city` or `province` makes the backend place the pharmacy on the map
  /// again, which the returned [LocationOutcome] reports, so send them only
  /// when they changed.
  Future<({PharmacyProfile profile, LocationOutcome location})> save(
      Map<String, dynamic> changes) async {
    final response =
        await _api.putEnvelope('/users/pharmacy/profile', body: changes);
    final profile = PharmacyProfile(response.data);
    current.value = profile;
    return (
      profile: profile,
      location: LocationOutcome.fromResponse(response.body),
    );
  }

  /// Uploads the pharmacy's logo, replacing any earlier one, and gives back
  /// its address (null if the server did not say). The server checks the
  /// file's bytes: JPEG, PNG or WEBP, up to [maxLogoBytes].
  Future<String?> uploadLogo({
    required Uint8List bytes,
    required String filename,
    required String contentType,
  }) async {
    final slash = contentType.indexOf('/');
    // Without a real image type Dio sends the part as
    // application/octet-stream.
    final media = slash > 0
        ? DioMediaType(
            contentType.substring(0, slash), contentType.substring(slash + 1))
        : DioMediaType('image', 'jpeg');
    final data = await _api.putMultipart(
      '/users/pharmacy/profile/logo',
      formData: FormData.fromMap({
        'logo': MultipartFile.fromBytes(bytes,
            filename: filename, contentType: media),
      }),
    );
    final url = data['profile_image'] ?? data['logoUrl'] ?? data['logo_url'];
    final saved = url is String && url.isNotEmpty ? url : null;
    if (saved != null) current.value = current.value?.withLogo(saved);
    return saved;
  }

  /// Takes the logo away. Fine when there is none.
  Future<void> removeLogo() async {
    await _api.delete('/users/pharmacy/profile/logo');
    current.value = current.value?.withLogo(null);
  }
}

/// The largest logo the server takes.
const maxLogoBytes = 5 * 1024 * 1024;

/// The image types a logo may be, by file extension.
const logoTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

const weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday'];

/// "08:00-18:00", "08:00-13:00, 14:00-18:00" or "Closed" for one day.
String hoursToText(List<String>? slots) {
  if (slots == null || slots.isEmpty) return 'Closed';
  return slots.join(', ');
}

final _slot = RegExp(r'^([01]\d|2[0-3]):[0-5]\d-([01]\d|2[0-3]):[0-5]\d$');

/// The day's slots from what was typed, or null when it cannot be read.
/// Blank or "closed" means closed.
List<String>? hoursFromText(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'closed') return const [];
  final slots = trimmed
      .split(',')
      .map((s) => s.replaceAll(RegExp(r'\s+'), '').replaceAll('–', '-'))
      .where((s) => s.isNotEmpty)
      .toList();
  if (slots.isEmpty || !slots.every(_slot.hasMatch)) return null;
  return slots;
}
