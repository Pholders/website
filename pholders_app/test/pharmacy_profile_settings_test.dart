import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pholders_app/core/network/api_exception.dart';
import 'package:pholders_app/features/pharmacy/settings/data/pharmacy_profile.dart';
import 'package:pholders_app/features/pharmacy/settings/presentation/pharmacy_details_page.dart';
import 'package:pholders_app/features/pharmacy/settings/presentation/pharmacy_personal_info_page.dart';
import 'package:pholders_app/features/pharmacy/settings/presentation/pharmacy_professional_page.dart';
import 'package:pholders_app/features/pharmacy/settings/presentation/pharmacy_profile_form.dart';
import 'package:pholders_app/shared/models/location_outcome.dart';

/// Stands in for the server: keeps the record, so what a page saves is what
/// the next page to open reads.
class _FakeRepo implements PharmacyProfileRepository {
  _FakeRepo(this.record);

  final Map<String, dynamic> record;
  final saves = <Map<String, dynamic>>[];
  Object? failSaveWith;

  /// What the next save says became of the map location.
  LocationOutcome location = const LocationOutcome();

  @override
  final ValueNotifier<PharmacyProfile?> current = ValueNotifier(null);

  @override
  Future<PharmacyProfile> fetch() async => PharmacyProfile({...record});

  @override
  Future<({PharmacyProfile profile, LocationOutcome location})> save(
      Map<String, dynamic> changes) async {
    if (failSaveWith != null) throw failSaveWith!;
    saves.add(changes);
    record.addAll(changes);
    return (profile: PharmacyProfile({...record}), location: location);
  }

  final uploads = <(String, String, int)>[];
  Object? failUploadWith;
  int removals = 0;

  @override
  Future<String?> uploadLogo({
    required Uint8List bytes,
    required String filename,
    required String contentType,
  }) async {
    if (failUploadWith != null) throw failUploadWith!;
    uploads.add((filename, contentType, bytes.length));
    return record['profile_image'] =
        'http://api.example.test/api/users/pharmacy/logos/logo-ab12.png';
  }

  @override
  Future<void> removeLogo() async {
    removals++;
    record['profile_image'] = null;
  }
}

Map<String, dynamic> _live() => {
      // The shape the live server returned for the seed pharmacy.
      'id': 17,
      'pharmacy_name': 'Bryanston Central Pharmacy',
      'first_name': 'Alice',
      'last_name': 'Johnson',
      'email': 'seed.pharm1@seed.test',
      'phone': '+27110001001',
      'license_number': 'SEED-PHARM-0001',
      'city': 'Bryanston',
      'province': 'Gauteng',
      'address': '123 Main Street, Bryanston',
      'zip_code': '2191',
      'operating_hours': null,
      'delivery_available': true,
      'delivery_radius': '5.00',
      'website': null,
      'description': 'Full-service pharmacy',
      'is_24_hours': true,
      'status': 'active',
    };

Future<void> _show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1500, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

Finder _field(String key) => find.byKey(ValueKey('pharmacy-field-$key'));

String _text(WidgetTester tester, String key) =>
    tester.widget<TextFormField>(_field(key)).controller!.text;

void main() {
  group('opening hours as typed', () {
    test('a range, two ranges, or closed', () {
      expect(hoursFromText('08:00-18:00'), ['08:00-18:00']);
      expect(hoursFromText('08:00 - 13:00, 14:00-18:00'),
          ['08:00-13:00', '14:00-18:00']);
      expect(hoursFromText('Closed'), isEmpty);
      expect(hoursFromText(''), isEmpty);
    });

    test('something that is not a time is refused', () {
      expect(hoursFromText('8am to 6pm'), isNull);
      expect(hoursFromText('25:00-26:00'), isNull);
    });

    test('a closed day reads as Closed', () {
      expect(hoursToText(const []), 'Closed');
      expect(hoursToText(null), 'Closed');
      expect(hoursToText(const ['09:00-13:00']), '09:00-13:00');
    });
  });

  testWidgets('personal information shows the real pharmacist, not a sample',
      (tester) async {
    await _show(tester, PharmacyPersonalInfoPage(repository: _FakeRepo(_live())));

    expect(_text(tester, 'first_name'), 'Alice');
    expect(_text(tester, 'last_name'), 'Johnson');
    expect(_text(tester, 'email'), 'seed.pharm1@seed.test');
    expect(find.text('Sam'), findsNothing);
    // Nothing is offered that the server cannot keep.
    expect(find.text('Username'), findsNothing);
    expect(find.text('Gender'), findsNothing);
    expect(find.text('Upload Photo'), findsNothing);
  });

  testWidgets('a changed name is saved and is there on the next visit',
      (tester) async {
    final repo = _FakeRepo(_live());
    await _show(tester, PharmacyPersonalInfoPage(repository: repo));

    await tester.enterText(_field('first_name'), 'Alicia');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();

    expect(repo.saves.single['first_name'], 'Alicia');
    // Email is shown, never sent: it changes elsewhere.
    expect(repo.saves.single.containsKey('email'), isFalse);

    // Like a refresh: a fresh page reads the server again.
    await tester.pumpWidget(const SizedBox());
    await _show(tester, PharmacyPersonalInfoPage(repository: repo));
    expect(_text(tester, 'first_name'), 'Alicia');
  });

  testWidgets('an empty required name is not sent', (tester) async {
    final repo = _FakeRepo(_live());
    await _show(tester, PharmacyPersonalInfoPage(repository: repo));
    await tester.enterText(_field('last_name'), '  ');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();
    expect(find.text('Surname is needed'), findsOneWidget);
    expect(repo.saves, isEmpty);
  });

  testWidgets('a failed save says so instead of claiming it saved',
      (tester) async {
    final repo = _FakeRepo(_live())
      ..failSaveWith = const ApiException(message: 'city cannot be empty');
    await _show(tester, PharmacyDetailsPage(repository: repo));
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pump();
    expect(find.text('city cannot be empty'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('pharmacy details save the location; the licence is read only',
      (tester) async {
    final repo = _FakeRepo(_live());
    await _show(tester, PharmacyDetailsPage(repository: repo));

    expect(_text(tester, 'pharmacy_name'), 'Bryanston Central Pharmacy');
    expect(tester.widget<TextField>(find.descendant(
            of: _field('license_number'), matching: find.byType(TextField)))
        .readOnly, isTrue);

    await tester.enterText(_field('zip_code'), '2021');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();

    final sent = repo.saves.single;
    expect(sent['zip_code'], '2021');
    // Unchanged, so not sent: any of these makes the backend place the
    // pharmacy on the map again.
    expect(sent.containsKey('address'), isFalse);
    expect(sent.containsKey('city'), isFalse);
    expect(sent.containsKey('province'), isFalse);
    expect(sent.containsKey('license_number'), isFalse);
    expect(sent.containsKey('status'), isFalse);
    expect(find.text('Your pharmacy profile is saved'), findsOneWidget);
  });

  testWidgets('a new address is sent, and a rough map place is mentioned',
      (tester) async {
    final repo = _FakeRepo(_live())
      ..location = const LocationOutcome(
          updated: true, precision: 'approximate', warning: 'Drop a pin');
    await _show(tester, PharmacyDetailsPage(repository: repo));

    await tester.enterText(_field('address'), '61 Jan Smuts Avenue, Rosebank');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();

    final sent = repo.saves.single;
    expect(sent['address'], '61 Jan Smuts Avenue, Rosebank');
    expect(sent.containsKey('city'), isFalse);
    expect(
        find.text('Your pharmacy profile is saved. The map shows your '
            'pharmacy at its suburb or town, not its exact street.'),
        findsOneWidget);
  });

  testWidgets('an address not found on the map says the pin did not move',
      (tester) async {
    final repo = _FakeRepo(_live())
      ..location = const LocationOutcome(warning: 'Not found');
    await _show(tester, PharmacyDetailsPage(repository: repo));

    await tester.enterText(_field('address'), 'Nowhere Lane');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();

    expect(find.textContaining('the map still shows your pharmacy where it was'),
        findsOneWidget);
  });

  testWidgets('hours are sent in the shape patients read', (tester) async {
    final repo = _FakeRepo(_live()..['is_24_hours'] = false);
    await _show(tester, PharmacyProfessionalPage(repository: repo));

    await tester.enterText(_field('hours-weekday'), '08:00-18:00');
    await tester.enterText(_field('hours-saturday'), '09:00-13:00');
    await tester.enterText(_field('hours-sunday'), 'Closed');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();

    final hours = repo.saves.single['operating_hours'] as Map;
    expect(hours['monday'], ['08:00-18:00']);
    expect(hours['friday'], ['08:00-18:00']);
    expect(hours['saturday'], ['09:00-13:00']);
    expect(hours['sunday'], isEmpty);
    expect(repo.saves.single['delivery_available'], isTrue);
    expect(repo.saves.single['delivery_radius'], 5.0);
  });

  testWidgets('hours that are not times are not sent', (tester) async {
    final repo = _FakeRepo(_live());
    await _show(tester, PharmacyProfessionalPage(repository: repo));
    await tester.enterText(_field('hours-weekday'), '8 till late');
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use 24-hour times'), findsOneWidget);
    expect(repo.saves, isEmpty);
  });

  testWidgets('turning delivery off clears the radius', (tester) async {
    final repo = _FakeRepo(_live());
    await _show(tester, PharmacyProfessionalPage(repository: repo));
    expect(_text(tester, 'radius'), '5');

    await tester.tap(find.byKey(const ValueKey('pharmacy-switch-delivers')));
    await tester.pumpAndSettle();
    expect(_field('radius'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pharmacy-save')));
    await tester.pumpAndSettle();

    expect(repo.saves.single['delivery_available'], isFalse);
    expect(repo.saves.single['delivery_radius'], isNull);
  });

  group('the logo', () {
    LogoPicker picks(String name, int size) =>
        () async => (bytes: Uint8List(size), name: name);

    Finder upload() => find.byKey(const ValueKey('pharmacy-logo-upload'));
    Finder remove() => find.byKey(const ValueKey('pharmacy-logo-remove'));

    testWidgets('with none, it offers an upload and nothing to remove',
        (tester) async {
      await _show(tester, PharmacyDetailsPage(repository: _FakeRepo(_live())));
      expect(find.byKey(const ValueKey('pharmacy-logo')), findsOneWidget);
      expect(find.byIcon(Icons.storefront_outlined), findsOneWidget);
      expect(find.text('Upload logo'), findsOneWidget);
      expect(remove(), findsNothing);
    });

    testWidgets('a chosen image uploads at once and shows', (tester) async {
      final repo = _FakeRepo(_live());
      await _show(tester, PharmacyDetailsPage(
          repository: repo, pickLogo: picks('Logo.PNG', 2048)));
      await tester.tap(upload());
      await tester.pumpAndSettle();

      expect(repo.uploads.single, ('Logo.PNG', 'image/png', 2048));
      // Uploading is not a profile save.
      expect(repo.saves, isEmpty);
      expect(find.text('Change logo'), findsOneWidget);
      expect(remove(), findsOneWidget);
      final image = tester.widget<Image>(find.descendant(
          of: find.byKey(const ValueKey('pharmacy-logo')),
          matching: find.byType(Image)));
      // Asked for over https, which is all an https page will load.
      expect((image.image as NetworkImage).url,
          'https://api.example.test/api/users/pharmacy/logos/logo-ab12.png');
    });

    testWidgets('an image over 5MB is refused before it is sent',
        (tester) async {
      final repo = _FakeRepo(_live());
      await _show(tester, PharmacyDetailsPage(
          repository: repo, pickLogo: picks('big.jpg', 6 * 1024 * 1024)));
      await tester.tap(upload());
      await tester.pumpAndSettle();
      expect(repo.uploads, isEmpty);
      expect(find.text('That image is 6.0MB. The limit is 5MB.'),
          findsOneWidget);
    });

    testWidgets('a file that is not JPEG, PNG or WEBP is refused',
        (tester) async {
      final repo = _FakeRepo(_live());
      await _show(tester, PharmacyDetailsPage(
          repository: repo, pickLogo: picks('logo.gif', 100)));
      await tester.tap(upload());
      await tester.pumpAndSettle();
      expect(repo.uploads, isEmpty);
      expect(find.text('Choose a JPEG, PNG or WEBP image.'), findsOneWidget);
    });

    testWidgets("the server's refusal is shown", (tester) async {
      final repo = _FakeRepo(_live())
        ..failUploadWith = const ApiException(
            message: 'The logo is too large. The limit is 5 MB.',
            statusCode: 413);
      await _show(tester, PharmacyDetailsPage(
          repository: repo, pickLogo: picks('logo.webp', 100)));
      await tester.tap(upload());
      await tester.pumpAndSettle();
      expect(find.text('The logo is too large. The limit is 5 MB.'),
          findsOneWidget);
      expect(find.text('Upload logo'), findsOneWidget);
    });

    testWidgets('a logo can be removed', (tester) async {
      final repo = _FakeRepo(_live()
        ..['profile_image'] = 'https://api.example.test/logos/old-1.png');
      await _show(tester, PharmacyDetailsPage(repository: repo));
      expect(find.text('Change logo'), findsOneWidget);
      await tester.tap(remove());
      await tester.pumpAndSettle();
      expect(repo.removals, 1);
      expect(find.text('Upload logo'), findsOneWidget);
      expect(remove(), findsNothing);
    });

    testWidgets('personal information has no logo', (tester) async {
      await _show(
          tester, PharmacyPersonalInfoPage(repository: _FakeRepo(_live())));
      expect(find.byKey(const ValueKey('pharmacy-logo')), findsNothing);
    });
  });
}
