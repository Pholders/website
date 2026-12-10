import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pholders_app/core/auth/token_storage.dart';
import 'package:pholders_app/core/network/api_client.dart';
import 'package:pholders_app/features/pharmacy/settings/data/pharmacy_profile.dart';
import 'package:pholders_app/shared/models/location_outcome.dart';

class _NoSession extends TokenStorage {
  const _NoSession() : super(const FlutterSecureStorage());
  @override
  Future<String?> readToken() async => null;
}

/// Answers every request with [reply].
class _Server implements HttpClientAdapter {
  _Server(this.reply);
  final Map<String, Object?> reply;

  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    return ResponseBody.fromString(jsonEncode(reply), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// A profile save says, beside `data`, what became of the map location.
void main() {
  test('the fields beside data reach the page', () async {
    final api = ApiClient(
      tokenStorage: const _NoSession(),
      dio: Dio()
        ..httpClientAdapter = _Server({
          'success': true,
          'message': 'Profile updated successfully',
          'location_updated': true,
          'location_precision': 'approximate',
          'location_warning': 'Drop a pin on the map',
          'data': {'id': 17, 'address': '61 Jan Smuts Avenue, Rosebank'},
        }),
    );
    final (:profile, :location) = await PharmacyProfileRepository(api)
        .save({'address': '61 Jan Smuts Avenue, Rosebank'});

    expect(profile.text('address'), '61 Jan Smuts Avenue, Rosebank');
    expect(location.updated, isTrue);
    expect(location.precision, 'approximate');
    expect(location.notice('pharmacy'), contains('suburb or town'));
  });

  test('an exact pin, or no location change, says nothing', () {
    expect(
        LocationOutcome.fromResponse({
          'location_updated': true,
          'location_precision': 'exact',
        }).notice('practice'),
        isNull);
    expect(LocationOutcome.fromResponse({'location_updated': false})
        .notice('practice'), isNull);
  });

  test('placed nowhere, it says nearby patients will not find it', () {
    final outcome = LocationOutcome.fromResponse({
      'location_updated': true,
      'location_precision': null,
      'location_warning': 'could not be placed',
    });
    expect(outcome.notice('practice'), contains("won't find your practice"));
  });

  test('never repeats the backend\'s "drop a pin": the app has no pin', () {
    final outcome = LocationOutcome.fromResponse({
      'location_updated': false,
      'location_warning': 'Drop a pin on the map to set your exact location.',
    });
    expect(outcome.notice('pharmacy'), isNot(contains('pin')));
    expect(outcome.notice('pharmacy'), contains('where it was'));
  });
}
