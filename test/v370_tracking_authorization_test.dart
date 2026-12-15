import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_public_tracking_sync.dart';
import 'package:v370_apk/v370_tracking_authorization.dart';

void main() {
  final publication = List.filled(64, 'a').join();
  final consultation = List.filled(64, 'b').join();
  late String? stored;
  late String? inquiry;
  V370TrackingAuthorization install() => V370TrackingAuthorization(
    readPublication: () async => stored,
    writePublication: (value) async {
      stored = value;
    },
    deletePublication: () async {
      stored = null;
    },
    readInquiry: () async => inquiry,
  );
  setUp(() {
    stored = null;
    inquiry = consultation;
  });

  test('receiving inquiries never authorizes publication', () async {
    expect(await install().readToken(), isNull);
    expect(V370PublicTrackingSync.publicationEnabled, isTrue);
  });
  test('invalid credentials are rejected without changing storage', () async {
    for (final bad in [
      '',
      'not-a-token',
      '${publication}0',
      publication.toUpperCase(),
    ]) {
      await expectLater(install().saveToken(bad), throwsFormatException);
    }
    expect(stored, isNull);
  });
  test('the inquiry credential cannot also authorize publication', () async {
    inquiry = consultation.toUpperCase();
    await expectLater(install().saveToken(consultation), throwsFormatException);
    expect(stored, isNull);
  });
  test(
    'separate capability survives reopening settings with live gate available',
    () async {
      await install().saveToken(publication);
      expect(await install().readToken(), publication);
      expect(inquiry, consultation);
      expect(V370PublicTrackingSync.publicationEnabled, isTrue);
    },
  );
  test('removing publication leaves inquiry credential intact', () async {
    await install().saveToken(publication);
    await install().removeToken();
    expect(await install().readToken(), isNull);
    expect(inquiry, consultation);
  });
  test('corrupted or later duplicated credential fails closed', () async {
    stored = 'invalid';
    expect(await install().readToken(), isNull);
    await install().saveToken(publication);
    inquiry = publication;
    expect(await install().readToken(), isNull);
  });
}
