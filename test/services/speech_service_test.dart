import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/services/speech_service.dart';
import '../support/fakes.dart';

void main() {
  late Directory tmp;
  late FakeTts tts;
  late FakePlayer player;
  late SpeechService speech;

  /// Bundled natural-voice clips the service believes are in the app bundle.
  late Set<String> bundledClips;
  var clipLoads = 0;
  late List<Duration> delays;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_speech');
    tts = FakeTts();
    player = FakePlayer();
    bundledClips = <String>{};
    clipLoads = 0;
    delays = [];
    speech = SpeechService(tts, player, docsDir: tmp, delay: (d) async {
      delays.add(d);
    }, bundledClips: () async {
      clipLoads++;
      return bundledClips;
    });
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('speakCard stops current utterance then speaks the en label', () async {
    await speech.speakCard(
        const SymbolCard(id: 'eat', labels: {'en': 'eat'}),
        language: 'en');
    expect(tts.calls, containsAllInOrder(['stop', 'lang:en-US', 'speak:eat']));
    expect(player.calls, contains('stop'));
  });

  test('speakCard with no label at all is a silent no-op', () async {
    await speech.speakCard(const SymbolCard(id: 'x', labels: {}),
        language: 'en');
    expect(tts.calls.where((c) => c.startsWith('speak:')), isEmpty);
  });

  test('recording wins over TTS and interrupts everything first', () async {
    Directory('${tmp.path}/recordings').createSync();
    File('${tmp.path}/recordings/eat_ur.m4a').writeAsStringSync('x');
    await speech.speakCard(
        const SymbolCard(
            id: 'eat',
            labels: {'en': 'eat', 'ur': 'کھانا'},
            recordings: {'ur': 'recordings/eat_ur.m4a'}),
        language: 'ur');
    expect(player.calls.last, 'play:${tmp.path}/recordings/eat_ur.m4a');
    expect(tts.calls, contains('stop'));
    expect(tts.calls.where((c) => c.startsWith('speak:')), isEmpty);
  });

  test('missing recording file falls back to ur TTS', () async {
    await speech.speakCard(
        const SymbolCard(
            id: 'eat',
            labels: {'en': 'eat', 'ur': 'کھانا'},
            recordings: {'ur': 'recordings/gone.m4a'}),
        language: 'ur');
    expect(tts.calls, containsAllInOrder(['lang:ur-PK', 'speak:کھانا']));
  });

  test('missing ur label falls back to en TTS with en voice', () async {
    await speech.speakCard(
        const SymbolCard(id: 'ball', labels: {'en': 'ball'}),
        language: 'ur');
    expect(tts.calls, containsAllInOrder(['lang:en-US', 'speak:ball']));
  });

  test('ar label sets lang:ar-SA; missing es label falls back to en voice',
      () async {
    await speech.speakCard(
        const SymbolCard(id: 'hug', labels: {'en': 'hug', 'ar': 'حضن'}),
        language: 'ar');
    expect(tts.calls, containsAllInOrder(['lang:ar-SA', 'speak:حضن']));
    tts.calls.clear();
    await speech.speakCard(
        const SymbolCard(id: 'ball', labels: {'en': 'ball'}),
        language: 'es');
    expect(tts.calls, containsAllInOrder(['lang:en-US', 'speak:ball']));
  });

  test('bundled clip wins over TTS and interrupts everything first', () async {
    bundledClips.add('assets/voice/ur/eat.mp3');
    await speech.speakCard(
        const SymbolCard(id: 'eat', labels: {'en': 'eat', 'ur': 'کھانا'}),
        language: 'ur');
    expect(player.calls.last, 'asset:assets/voice/ur/eat.mp3');
    expect(tts.calls, contains('stop'));
    expect(tts.calls.where((c) => c.startsWith('speak:')), isEmpty);
  });

  test('parent recording wins over the bundled clip', () async {
    bundledClips.add('assets/voice/ur/eat.mp3');
    Directory('${tmp.path}/recordings').createSync();
    File('${tmp.path}/recordings/eat_ur.m4a').writeAsStringSync('x');
    await speech.speakCard(
        const SymbolCard(
            id: 'eat',
            labels: {'en': 'eat', 'ur': 'کھانا'},
            recordings: {'ur': 'recordings/eat_ur.m4a'}),
        language: 'ur');
    expect(player.calls.last, 'play:${tmp.path}/recordings/eat_ur.m4a');
    expect(player.calls.where((c) => c.startsWith('asset:')), isEmpty);
  });

  test('missing ur label uses the bundled en clip before en TTS', () async {
    bundledClips.add('assets/voice/en/ball.mp3');
    await speech.speakCard(
        const SymbolCard(id: 'ball', labels: {'en': 'ball'}),
        language: 'ur');
    expect(player.calls.last, 'asset:assets/voice/en/ball.mp3');
    expect(tts.calls.where((c) => c.startsWith('speak:')), isEmpty);
  });

  test('clip set loads once and a loader failure degrades to TTS', () async {
    bundledClips.add('assets/voice/en/eat.mp3');
    const card = SymbolCard(id: 'eat', labels: {'en': 'eat'});
    await speech.speakCard(card, language: 'en');
    await speech.speakCard(card, language: 'en');
    expect(clipLoads, 1);

    final broken = SpeechService(tts, player,
        docsDir: tmp, bundledClips: () async => throw StateError('boom'));
    tts.calls.clear();
    await broken.speakCard(card, language: 'en');
    expect(tts.calls, containsAllInOrder(['lang:en-US', 'speak:eat']));
  });

  test('speakText speaks with the requested language voice', () async {
    await speech.speakText('good night', language: 'en');
    expect(tts.calls, containsAllInOrder(['stop', 'lang:en-US', 'speak:good night']));
    await speech.speakText('   ', language: 'en');
    expect(tts.calls.where((c) => c == 'speak:'), isEmpty);
  });

  test('configure sets rate and language; languageAvailable asks the tts',
      () async {
    await speech.configure(rate: 0.5, language: 'ur');
    expect(tts.calls, containsAllInOrder(['init', 'rate:0.5', 'lang:ur-PK']));
    expect(await speech.languageAvailable('ur'), isTrue);
    tts.unavailable.add('ur-PK');
    expect(await speech.languageAvailable('ur'), isFalse);
    tts.unavailable.add('es-ES');
    expect(await speech.languageAvailable('es'), isFalse);
    expect(await speech.languageAvailable('fr'), isTrue);
  });

  test('boy or girl goes to the tts with every spoken text', () async {
    await speech.configure(
        rate: 0.5, language: 'en', gender: ChildGender.boy);
    expect(tts.calls, contains('lang:en-US:boy'));
    tts.calls.clear();
    await speech.speakText('good night', language: 'ur');
    expect(tts.calls,
        containsAllInOrder(['stop', 'lang:ur-PK:boy', 'speak:good night']));
    await speech.speakCard(const SymbolCard(id: 'eat', labels: {'en': 'eat'}),
        language: 'en');
    expect(tts.calls, containsAllInOrder(['lang:en-US:boy', 'speak:eat']));
  });

  test('voiceAvailable asks the tts for that language and child', () async {
    expect(await speech.voiceAvailable('ur', ChildGender.boy), isTrue);
    tts.noVoice.add('ur-PK:boy');
    expect(await speech.voiceAvailable('ur', ChildGender.boy), isFalse);
    expect(await speech.voiceAvailable('ur', ChildGender.girl), isTrue);
  });

  group('female clips', () {
    const eat = SymbolCard(id: 'eat', labels: {'en': 'eat'});
    test('prefers <id>.f.mp3 when listed', () async {
      bundledClips = {'assets/voice/en/eat.f.mp3', 'assets/voice/en/eat.mp3'};
      await speech.speakCard(eat, language: 'en', female: true);
      expect(player.calls.last, 'asset:assets/voice/en/eat.f.mp3');
    });
    test('falls back to <id>.mp3', () async {
      bundledClips = {'assets/voice/en/eat.mp3'};
      await speech.speakCard(eat, language: 'en', female: true);
      expect(player.calls.last, 'asset:assets/voice/en/eat.mp3');
    });
    test('male default ignores .f clips', () async {
      bundledClips = {'assets/voice/en/eat.f.mp3', 'assets/voice/en/eat.mp3'};
      await speech.speakCard(eat, language: 'en');
      expect(player.calls.last, 'asset:assets/voice/en/eat.mp3');
    });
  });

  group('speakSentence', () {
    const i = SymbolCard(id: 'i', labels: {'en': 'I', 'ur': 'میں'});
    const want = SymbolCard(id: 'want', labels: {'en': 'want'});
    const go = SymbolCard(id: 'go', labels: {'en': 'go'});

    test('voice available: one utterance of all labels', () async {
      await speech.speakSentence([i, want, go], language: 'en');
      expect(tts.calls.last, 'speak:I want go');
      expect(tts.calls.where((c) => c == 'stop'), hasLength(1));
      expect(tts.calls.where((c) => c.startsWith('speak')), hasLength(1));
    });

    test('text is spoken as one utterance', () async {
      await speech.speakSentence([i, want, go],
          language: 'en', text: 'I want to go');
      expect(tts.calls, contains('speak:I want to go'));
      expect(tts.calls.where((c) => c.startsWith('speak')), hasLength(1));
    });

    test('no voice: text is ignored and words play one by one', () async {
      tts.unavailable.add('ur-PK');
      await speech.speakSentence([i, want], language: 'ur', text: 'whole line');
      expect(tts.calls.where((c) => c.startsWith('speak')),
          ['speakWait:میں', 'speakWait:want']);
      expect(delays, [const Duration(milliseconds: 300)]);
    });

    test('voice missing: words one after another with a gap', () async {
      tts.unavailable.add('ur-PK');
      Directory('${tmp.path}/recordings').createSync();
      File('${tmp.path}/recordings/i.m4a').writeAsStringSync('x');
      bundledClips = {'assets/voice/ur/want.mp3'};
      await speech.speakSentence([
        const SymbolCard(
            id: 'i',
            labels: {'en': 'I', 'ur': 'میں'},
            recordings: {'ur': 'recordings/i.m4a'}),
        const SymbolCard(id: 'want', labels: {'en': 'want', 'ur': 'چاہیے'}),
      ], language: 'ur');
      expect(player.calls.where((c) => c.contains('Wait:')).toList(), [
        'playWait:${tmp.path}/recordings/i.m4a',
        'assetWait:assets/voice/ur/want.mp3',
      ]);
      expect(delays, [const Duration(milliseconds: 300)]);
      expect(tts.calls.where((c) => c.startsWith('speak')), isEmpty);
    });

    test('word with only TTS waits on speakWait', () async {
      tts.unavailable.add('ur-PK');
      await speech.speakSentence([i], language: 'ur');
      expect(tts.calls, containsAllInOrder(['lang:ur-PK', 'speakWait:میں']));
    });

    test('availability check throwing counts as unavailable', () async {
      final s = SpeechService(_ThrowingAvailability(), player,
          docsDir: tmp, delay: (_) async {}, bundledClips: () async => {});
      await s.speakSentence([i, want], language: 'en');
    });

    test('a new tap during a word stops the rest of the sentence', () async {
      tts.unavailable.add('ur-PK');
      final waiting = _StopReleasesPlayer();
      final s = SpeechService(tts, waiting,
          docsDir: tmp, delay: (d) async => delays.add(d),
          bundledClips: () async => {
                'assets/voice/ur/a.mp3',
                'assets/voice/ur/b.mp3',
                'assets/voice/ur/c.mp3',
              });
      final done = s.speakSentence([
        for (final id in ['a', 'b', 'c'])
          SymbolCard(id: id, labels: {'en': id, 'ur': id})
      ], language: 'ur');
      while (waiting.calls.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      await s.stopAll();
      await done;
      expect(waiting.calls.where((c) => c.startsWith('assetWait:')),
          ['assetWait:assets/voice/ur/a.mp3']);
      expect(delays, isEmpty);
    });

    test('player errors never escape speakSentence', () async {
      tts.unavailable.add('ur-PK');
      final s = SpeechService(tts, _ThrowingPlayer(),
          docsDir: tmp, delay: (_) async {},
          bundledClips: () async => {'assets/voice/ur/a.mp3'});
      await s.speakSentence([
        const SymbolCard(id: 'a', labels: {'en': 'a', 'ur': 'a'})
      ], language: 'ur');
    });

    test('empty list does nothing', () async {
      await speech.speakSentence([], language: 'en');
      expect(tts.calls, isEmpty);
      expect(player.calls, isEmpty);
    });
  });
}

class _ThrowingAvailability extends FakeTts {
  @override
  Future<bool> isLanguageAvailable(String tag) async => throw StateError('x');
}

/// Waits only finish when stop() is called, like a clip that never completes.
class _StopReleasesPlayer extends FakePlayer {
  Completer<void>? _release;
  @override
  Future<void> playAssetAndWait(String key) async {
    calls.add('assetWait:$key');
    await (_release = Completer<void>()).future;
  }

  @override
  Future<void> stop() async {
    _release?.complete();
  }
}

class _ThrowingPlayer extends FakePlayer {
  @override
  Future<void> playAssetAndWait(String key) async => throw StateError('x');
}
