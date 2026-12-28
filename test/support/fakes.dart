import 'dart:async';

import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/services/audio_recorder.dart';
import 'package:bolo/services/recording_player.dart';
import 'package:bolo/services/speech_service.dart';

/// Shared test fakes for the TTS/recording/playback seams. Kept in one place
/// so widget and provider tests don't grow their own copy-pasted variant
/// every time the `Tts`/`Recorder`/`RecordingPlayer` interfaces gain a member.
///
/// Standard `ParentScreen` override set (see `parent_screen_test.dart` and
/// `diagnostics_toggle_test.dart`): boardStoreProvider, ttsProvider,
/// recordingPlayerProvider, recorderProvider, docsDirProvider, and — as of
/// the store-channel bootstrap (Task 18) — `settingsStoreProvider.overrideWithValue(SettingsStore(tmp))`.
/// `settingsProvider` is watched in every build (the Whole sentences setting,
/// and in the store build the diagnostics toggle), so the override belongs in
/// every pump helper.
class FakeTts implements Tts {
  final calls = <String>[];

  /// TTS tags to report as missing (e.g. add 'ur-PK' to simulate a phone
  /// without an Urdu voice).
  final unavailable = <String>{};

  /// 'tag:gender' pairs the phone has no matching voice for, e.g. 'ur-PK:boy'.
  final noVoice = <String>{};
  @override
  Future<void> init() async => calls.add('init');
  @override
  Future<void> setSpeechRate(double rate) async => calls.add('rate:$rate');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> speak(String text) async => calls.add('speak:$text');
  @override
  Future<void> speakAndWait(String text) async => calls.add('speakWait:$text');
  @override
  Future<void> setLanguage(String tag, {ChildGender? gender}) async =>
      calls.add(gender == null ? 'lang:$tag' : 'lang:$tag:${gender.name}');
  @override
  Future<bool> isLanguageAvailable(String tag) async =>
      !unavailable.contains(tag);
  @override
  Future<bool> hasVoice(String tag, ChildGender gender) async =>
      !noVoice.contains('$tag:${gender.name}');
}

class FakePlayer implements RecordingPlayer {
  final calls = <String>[];
  @override
  Future<void> play(String p) async => calls.add('play:$p');
  @override
  Future<void> playAsset(String key) async => calls.add('asset:$key');
  @override
  Future<void> playAndWait(String p) async => calls.add('playWait:$p');
  @override
  Future<void> playAssetAndWait(String key) async =>
      calls.add('assetWait:$key');
  @override
  Future<void> stop() async => calls.add('stop');
}

class FakeRecorder implements Recorder {
  final calls = <String>[];
  bool _rec = false;
  @override
  bool get isRecording => _rec;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<void> start(String path) async {
    calls.add('start:$path');
    _rec = true;
  }

  @override
  Future<String?> stop() async {
    if (!_rec) return null;
    _rec = false;
    final path = calls.last.substring('start:'.length);
    calls.add('stop');
    return path;
  }
}

/// Each answer stays pending until the test completes it.
class FakeFillModel implements FillModel {
  final calls = <({String system, String words})>[];
  final _answers = <Completer<String>>[];
  bool fail = false;
  bool installFails = false;
  bool installed = true;
  bool bundled = false;
  bool checkFails = false;
  int installs = 0;
  int cancels = 0;
  int removes = 0;

  /// When set, install stays pending until it completes.
  Completer<void>? installGate;

  /// When set, isInstalled stays pending until it completes.
  Completer<void>? checkGate;

  void complete(int call, String text) => _answers[call].complete(text);

  @override
  Future<bool> isInstalled() async {
    if (checkFails) throw Exception('check failed');
    if (checkGate != null) await checkGate!.future;
    return installed;
  }

  @override
  Future<bool> isBundled() async => bundled;

  @override
  Future<void> install(void Function(int percent) onProgress) async {
    installs++;
    if (installFails) throw Exception('install failed');
    if (installGate != null) await installGate!.future;
    onProgress(100);
    installed = true;
  }

  @override
  Future<void> cancelInstall() async {
    cancels++;
    installGate?.completeError(Exception('cancelled'));
  }

  @override
  Future<void> remove() async {
    removes++;
    installed = false;
  }
  @override
  Future<String> answer({
    required String system,
    required List<(String, String)> shots,
    required String words,
  }) {
    calls.add((system: system, words: words));
    final answer = Completer<String>();
    _answers.add(answer);
    if (fail) return Future.error(Exception('model failed'));
    return answer.future;
  }
}
