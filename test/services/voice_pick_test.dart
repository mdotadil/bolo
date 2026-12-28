import 'package:bolo/models/board.dart';
import 'package:bolo/services/speech_service.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, String> _android(String name, String locale,
        {bool installed = true}) =>
    {
      'name': name,
      'locale': locale,
      'features': installed ? 'networkTimeoutMs' : 'notInstalled',
    };

Map<String, String> _ios(String name, String locale, String gender, String id,
        {String quality = 'default'}) =>
    {
      'name': name,
      'locale': locale,
      'gender': gender,
      'quality': quality,
      'identifier': id,
    };

void main() {
  group('Android', () {
    final voices = [
      _android('en-US-language', 'en-US'),
      _android('en-us-x-iog-local', 'en-US'),
      _android('en-us-x-iom-local', 'en-US'),
      _android('ur-pk-x-cfn-local', 'ur-PK'),
      _android('ur-in-x-urb-local', 'ur-IN'),
      _android('fr-fr-x-frd-local', 'fr-FR', installed: false),
    ];
    Map<String, String>? pick(String tag, ChildGender? g) =>
        pickVoice(voices, tag, g, android: true);

    test('a boy gets the listed man, a girl the listed woman', () {
      expect(pick('en-US', ChildGender.boy),
          {'name': 'en-us-x-iom-local', 'locale': 'en-US'});
      expect(pick('en-US', ChildGender.girl),
          {'name': 'en-us-x-iog-local', 'locale': 'en-US'});
    });

    test('the Urdu man is the India voice, set with its own locale', () {
      expect(pick('ur-PK', ChildGender.boy),
          {'name': 'ur-in-x-urb-local', 'locale': 'ur-IN'});
      expect(pick('ur-PK', ChildGender.girl),
          {'name': 'ur-pk-x-cfn-local', 'locale': 'ur-PK'});
    });

    test('nothing is picked when the choice is unknown or cannot speak', () {
      expect(pick('en-US', null), isNull, reason: 'boy or girl never set');
      expect(pick('fr-FR', ChildGender.boy), isNull, reason: 'not downloaded');
      expect(pick('es-ES', ChildGender.boy), isNull, reason: 'not on phone');
      expect(
          pickVoice([_android('SMTl03', 'en-US')], 'en-US', ChildGender.boy,
              android: true),
          isNull,
          reason: "another maker's voice engine");
    });
  });

  group('iPhone', () {
    final samantha = _ios('Samantha', 'en-US', 'female',
        'com.apple.voice.super-compact.en-US.Samantha');
    final fred = _ios(
        'Fred', 'en-US', 'male', 'com.apple.speech.synthesis.voice.Fred');
    final eddy =
        _ios('Eddy', 'en-US', 'male', 'com.apple.eloquence.en-US.Eddy');
    final daniel = _ios(
        'Daniel', 'en-GB', 'male', 'com.apple.voice.compact.en-GB.Daniel');
    final thomas = _ios('Thomas', 'fr-FR', 'male',
        'com.apple.voice.super-compact.fr-FR.Thomas');
    final amelie = _ios(
        'Amélie', 'fr-CA', 'female', 'com.apple.voice.compact.fr-CA.Amelie');
    final majed = _ios(
        'Majed', 'ar-001', 'male', 'com.apple.voice.super-compact.ar-001.Maged');
    final stock = [samantha, fred, eddy, daniel, thomas, amelie, majed];
    String? pick(List<Map<String, String>> voices, String tag, ChildGender? g) =>
        pickVoice(voices, tag, g, android: false)?['identifier'];

    test('robot and joke voices are never picked', () {
      // Fred and Eddy are US men too, but not real voices.
      expect(pick(stock, 'en-US', ChildGender.boy), daniel['identifier']);
    });

    test('the same region wins, then the better quality', () {
      final evan = _ios(
          'Evan', 'en-US', 'male', 'com.apple.voice.compact.en-US.Evan');
      final evanBetter = _ios(
          'Evan', 'en-US', 'male', 'com.apple.voice.enhanced.en-US.Evan',
          quality: 'enhanced');
      final danielBest = _ios(
          'Daniel', 'en-GB', 'male', 'com.apple.voice.premium.en-GB.Daniel',
          quality: 'premium');
      expect(pick([...stock, danielBest, evan], 'en-US', ChildGender.boy),
          evan['identifier']);
      expect(pick([...stock, evan, evanBetter], 'en-US', ChildGender.boy),
          evanBetter['identifier']);
    });

    test('a girl gets a woman from another region when hers has none', () {
      expect(pick(stock, 'fr-FR', ChildGender.girl), amelie['identifier']);
      expect(pick(stock, 'en-US', ChildGender.girl), samantha['identifier']);
    });

    test('no match is no pick', () {
      expect(pick(stock, 'ar-SA', ChildGender.girl), isNull);
      expect(pick(stock, 'ur-PK', ChildGender.boy), isNull);
      expect(pick(stock, 'en-US', null), isNull,
          reason: 'the phone already has a voice for exactly this language');
    });

    test('with no boy or girl, a language under another region still speaks',
        () {
      // The iPhone calls its Arabic voice ar-001, Bolo asks for ar-SA.
      expect(pick(stock, 'ar-SA', null), majed['identifier']);
      expect(pick(stock, 'ur-PK', null), isNull);
    });
  });
}
