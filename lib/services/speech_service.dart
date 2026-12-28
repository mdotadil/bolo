import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../models/board.dart';
import 'recording_player.dart';

/// Asset keys of the bundled natural-voice clips
/// (`assets/voice/<lang>/<cardId>.mp3`), generated offline from the default
/// boards by tools/split_voice_clips.py (see tools/VOICE_SETUP.md).
Future<Set<String>> loadBundledVoiceClips() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return manifest
      .listAssets()
      .where((key) => key.startsWith('assets/voice/') && key.endsWith('.mp3'))
      .toSet();
}

abstract class Tts {
  Future<void> init();
  Future<void> setSpeechRate(double rate);
  Future<void> stop();
  Future<void> speak(String text);

  /// Completes when the utterance has finished (not just started).
  Future<void> speakAndWait(String text);

  /// Sets the language, and the phone voice that matches [gender] when the
  /// phone has one.
  Future<void> setLanguage(String tag, {ChildGender? gender});
  Future<bool> isLanguageAvailable(String tag);

  /// Whether the phone has a voice for [tag] that matches [gender].
  Future<bool> hasVoice(String tag, ChildGender gender);
}

/// Google's Android voices as (man, woman) per language tag. English and Urdu
/// were checked by pitch on the emulator (2026-12-28); Arabic, French and
/// Spanish come from Readium's list (github.com/readium/speech, json/).
/// Pakistan Urdu has no man, so the boy voice is the India one (Adil's pick).
const _googleVoices = {
  'en-US': ('en-us-x-iom-local', 'en-us-x-iog-local'),
  'ur-PK': ('ur-in-x-urb-local', 'ur-pk-x-cfn-local'),
  'ar-SA': ('ar-xa-x-ard-local', 'ar-xa-x-arc-local'),
  'fr-FR': ('fr-fr-x-frd-local', 'fr-fr-x-frc-local'),
  'es-ES': ('es-es-x-eed-local', 'es-es-x-eee-local'),
};

/// The voice for [tag] that matches [gender], out of the plugin's [voices]
/// list, or null to leave the phone's usual voice. With no [gender] it only
/// helps an iPhone that files the language under another region (its Arabic
/// voice is ar-001, Bolo asks for ar-SA).
Map<String, String>? pickVoice(
    List<Map> voices, String tag, ChildGender? gender,
    {required bool android}) {
  if (android) {
    final names = _googleVoices[tag];
    if (gender == null || names == null) return null;
    final name = gender == ChildGender.boy ? names.$1 : names.$2;
    for (final v in voices) {
      if (v['name'] == name && !'${v['features']}'.contains('notInstalled')) {
        return {'name': name, 'locale': '${v['locale']}'};
      }
    }
    return null;
  }
  final language = tag.split('-').first.toLowerCase();
  bool exact(Map v) => '${v['locale']}'.toLowerCase() == tag.toLowerCase();
  // Apple's real voices only: the rest are jokes and robots (Fred, Eddy).
  final real = voices.where((v) {
    final id = '${v['identifier']}';
    return '${v['locale']}'.toLowerCase().split('-').first == language &&
        (id.startsWith('com.apple.voice.') ||
            id.startsWith('com.apple.ttsbundle.'));
  });
  if (gender == null && real.any(exact)) return null;
  final wanted = switch (gender) {
    ChildGender.boy => 'male',
    ChildGender.girl => 'female',
    null => null,
  };
  // The child's own region first, then the better quality.
  int score(Map v) =>
      (exact(v) ? 10 : 0) +
      (const {'premium': 2, 'enhanced': 1}[v['quality']] ?? 0);
  Map? best;
  for (final v in real) {
    if (wanted != null && v['gender'] != wanted) continue;
    if (best == null || score(v) > score(best)) best = v;
  }
  return best?.map((k, v) => MapEntry('$k', '$v'));
}

/// Production adapter. The iOS audio category is the load-bearing part:
/// `playback` makes speech audible with the silent switch on.
class FlutterTtsAdapter implements Tts {
  final FlutterTts _tts = FlutterTts();

  @override
  Future<void> init() async {
    if (Platform.isIOS) {
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [IosTextToSpeechAudioCategoryOptions.duckOthers],
        IosTextToSpeechAudioMode.defaultMode,
      );
    }
    await _tts.setLanguage('en-US');
    await _tts.awaitSpeakCompletion(false);
  }

  @override
  Future<void> setSpeechRate(double rate) => _tts.setSpeechRate(rate);
  @override
  Future<void> stop() => _tts.stop();
  @override
  Future<void> speak(String text) => _tts.speak(text);
  @override
  Future<void> speakAndWait(String text) async {
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.speak(text).timeout(const Duration(seconds: 10),
          onTimeout: () {});
    } finally {
      await _tts.awaitSpeakCompletion(false);
    }
  }

  List<Map>? _voices;

  /// [fresh] asks the phone again, so a voice downloaded since is found.
  Future<Map<String, String>?> _pick(String tag, ChildGender? gender,
      {bool fresh = false}) async {
    if (Platform.isAndroid && gender == null) return null;
    try {
      if (fresh || _voices == null) {
        _voices = ((await _tts.getVoices) as List?)?.cast<Map>() ?? const [];
      }
    } catch (_) {
      return null; // no list: the phone's usual voice
    }
    return pickVoice(_voices!, tag, gender, android: Platform.isAndroid);
  }

  @override
  Future<void> setLanguage(String tag, {ChildGender? gender}) async {
    await _tts.setLanguage(tag); // also drops the voice set before
    final voice = await _pick(tag, gender) ?? await _pick(tag, null);
    if (voice != null) await _tts.setVoice(voice);
  }

  @override
  Future<bool> isLanguageAvailable(String tag) async =>
      (await _tts.isLanguageAvailable(tag)) == true ||
      await _pick(tag, null) != null;

  @override
  Future<bool> hasVoice(String tag, ChildGender gender) async =>
      await _pick(tag, gender, fresh: true) != null;
}

class SpeechService {
  SpeechService(this._tts, this._player,
      {required this._docsDir,
      Future<Set<String>> Function()? bundledClips,
      this._delay = Future.delayed})
      : _loadBundledClips = bundledClips ?? loadBundledVoiceClips;

  /// One entry per supportedLanguages member (kept in the same order).
  static const _ttsTag = {
    'en': 'en-US',
    'ur': 'ur-PK',
    'ar': 'ar-SA',
    'fr': 'fr-FR',
    'es': 'es-ES',
  };

  final Tts _tts;
  final RecordingPlayer _player;
  final Directory _docsDir;
  final Future<void> Function(Duration) _delay;
  final Future<Set<String>> Function() _loadBundledClips;
  Future<Set<String>>? _clipsFuture;
  bool _initialized = false;
  ChildGender? _gender;

  /// Bundled clip keys, loaded once. A load failure means "no clips", never
  /// an error: the card still speaks through TTS.
  Future<Set<String>> _bundledClips() => _clipsFuture ??= () async {
        try {
          return await _loadBundledClips();
        } catch (_) {
          return <String>{};
        }
      }();

  /// [gender] is the child's: the phone voice follows it from here on.
  Future<void> configure(
      {required double rate,
      String language = 'en',
      ChildGender? gender}) async {
    _gender = gender;
    if (!_initialized) {
      await _tts.init();
      _initialized = true;
    }
    await _tts.setSpeechRate(rate);
    await _tts.setLanguage(_ttsTag[language] ?? 'en-US', gender: gender);
  }

  /// Whether the phone has a voice for [language] that matches [gender].
  /// Drives the parent-mode "no man's voice" note.
  Future<bool> voiceAvailable(String language, ChildGender gender) =>
      _tts.hasVoice(_ttsTag[language] ?? 'en-US', gender);

  /// Whether the device has a TTS voice for [language] (a supportedLanguages
  /// code). Drives the parent-mode "voice not available" note.
  Future<bool> languageAvailable(String language) =>
      _tts.isLanguageAvailable(_ttsTag[language] ?? 'en-US');

  /// New speech always interrupts everything; nothing queues.
  Future<void> stopAll() async {
    _generation++;
    await _halt();
  }

  /// Bumped by every [stopAll]; a word-by-word sentence gives up when it moves.
  int _generation = 0;

  /// A sentence's own words must not bump the generation, or the sentence
  /// would think it was interrupted.
  Future<void> _interrupt(bool ownWord) => ownWord ? _halt() : stopAll();

  Future<void> _halt() async {
    await _player.stop();
    await _tts.stop();
  }

  /// Priority: parent recording, bundled natural-voice clip, device TTS —
  /// first in the active language, then falling back to English. [female]
  /// tries `<id>.f.mp3` before `<id>.mp3`.
  Future<void> speakCard(SymbolCard card,
          {required String language, bool female = false}) =>
      _speakCard(card, language, female: female, wait: false);

  /// A sentence: one utterance ([text] if given) when the phone has a voice
  /// for [language], otherwise the words' recordings/clips/TTS played one after
  /// another.
  Future<void> speakSentence(List<SymbolCard> cards,
      {required String language, bool female = false, String? text}) async {
    try {
      await _speakSentence(cards, language, female, text);
    } catch (_) {} // calm silence, never an error
  }

  Future<void> _speakSentence(
      List<SymbolCard> cards, String language, bool female,
      String? text) async {
    if (cards.isEmpty) return;
    var voice = false;
    try {
      voice = await languageAvailable(language);
    } catch (_) {}
    if (voice) {
      final words = [
        for (final c in cards) c.labels[language] ?? c.labels['en'] ?? ''
      ].where((w) => w.isNotEmpty);
      await speakText(text ?? words.join(' '), language: language);
      return;
    }
    await stopAll();
    final generation = _generation;
    for (var i = 0; i < cards.length; i++) {
      if (i > 0) {
        await _delay(const Duration(milliseconds: 300));
        if (_generation != generation) return;
      }
      await _speakCard(cards[i], language, female: female, wait: true);
      if (_generation != generation) return;
    }
  }

  /// The one chain behind both paths; [wait] only changes whether each step
  /// completes after the audio has finished.
  Future<void> _speakCard(SymbolCard card, String language,
      {required bool female, required bool wait}) async {
    final relative = card.recordings[language];
    if (relative != null) {
      final file = File('${_docsDir.path}/$relative');
      if (file.existsSync()) {
        await _interrupt(wait);
        await (wait ? _player.playAndWait(file.path) : _player.play(file.path));
        return;
      }
    }
    if (await _playBundledClip(card.id, language, female, wait)) return;
    final label = card.labels[language];
    if (label != null && label.isNotEmpty) {
      await _speak(label, language, wait);
      return;
    }
    final en = card.labels['en'];
    if (en == null || en.isEmpty) return; // calm silence, never an error
    if (language != 'en' &&
        await _playBundledClip(card.id, 'en', female, wait)) {
      return;
    }
    await _speak(en, 'en', wait);
  }

  Future<bool> _playBundledClip(
      String cardId, String language, bool female, bool wait) async {
    final clips = await _bundledClips();
    final base = 'assets/voice/$language/$cardId';
    final key = [if (female) '$base.f.mp3', '$base.mp3']
        .where(clips.contains)
        .firstOrNull;
    if (key == null) return false;
    await _interrupt(wait);
    await (wait ? _player.playAssetAndWait(key) : _player.playAsset(key));
    return true;
  }

  Future<void> speakText(String text, {required String language}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await _speak(trimmed, language, false);
  }

  Future<void> _speak(String text, String language, bool wait) async {
    await _interrupt(wait);
    await _tts.setLanguage(_ttsTag[language] ?? 'en-US', gender: _gender);
    await (wait ? _tts.speakAndWait(text) : _tts.speak(text));
  }
}
