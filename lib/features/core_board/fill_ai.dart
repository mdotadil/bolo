import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/ai_support.dart';
import '../../services/settings_store.dart';
import '../board/board_providers.dart';
import 'fill_providers.dart';
import 'sentence.dart';

abstract class FillModel {
  Future<bool> isInstalled();

  /// True when this build carries the model file: [install] then copies it,
  /// with no download.
  Future<bool> isBundled();

  /// Downloads the model, or copies it when [isBundled]. onProgress gets 0 to
  /// 100 for a download and only 100 for a copy. Throws when it fails or is
  /// cancelled.
  Future<void> install(void Function(int percent) onProgress);

  /// Stops a running install; the pending [install] call then throws.
  Future<void> cancelInstall();
  Future<void> remove();

  /// One answer. Loads the model on first use. Throws on any failure.
  Future<String> answer({
    required String system,
    required List<(String words, String sentence)> shots,
    required String words,
  });
}

/// Read only when a request runs: the model must not be made at app start.
final fillModelProvider = Provider<FillModel>(
  (ref) => throw UnimplementedError('override in main'),
);

// fr and es examples are untested; the rest are as tested (spec appendix).
const _prompts = {
  'en': (
    'English',
    [
      ('I want drink juice', 'I want to drink juice.'),
      ('you happy', 'You are happy.'),
      ('where ball', 'Where is the ball?'),
    ],
  ),
  'ur': (
    'Urdu',
    [
      ('میں چاہیے پانی', 'مجھے پانی چاہیے۔'),
      ('آپ خوش', 'آپ خوش ہیں۔'),
      ('کہاں گیند', 'گیند کہاں ہے؟'),
    ],
  ),
  'ar': (
    'Arabic',
    [
      ('أنا أريد شرب عصير', 'أنا أريد أن أشرب عصيرًا.'),
      ('أنت سعيد', 'أنت سعيد.'),
      ('أين كرة', 'أين الكرة؟'),
    ],
  ),
  'fr': (
    'French',
    [
      ('moi je veux boire jus', 'Je veux boire du jus.'),
      ('toi content', 'Tu es content.'),
      ('où ballon', 'Où est le ballon ?'),
    ],
  ),
  'es': (
    'Spanish',
    [
      ('yo quiero beber jugo', 'Yo quiero beber jugo.'),
      ('tú feliz', 'Tú estás feliz.'),
      ('dónde pelota', '¿Dónde está la pelota?'),
    ],
  ),
};

/// Throws for a language with no examples.
({String system, List<(String, String)> shots}) fillPrompt(String language) {
  final (name, shots) = _prompts[language]!;
  return (
    system:
        'A child taps picture-board words. Turn the words into one short, '
        "natural sentence in $name. Keep every word's meaning. Add only small "
        'grammar words. Do not add new ideas. Reply with the sentence only.',
    shots: shots,
  );
}

/// The answer's first line, trimmed. null (use the plain words) when it is
/// empty, longer than 2 * tiles + 6 words, leaves out more than
/// (tiles - 1) ~/ 2 of the tapped [labels], or leaves out any of [keep]. Those
/// must be whole words: a dropped "no" is still inside "plátano".
String? guardAnswer(
  String raw,
  List<String> labels, {
  Iterable<String> keep = const [],
}) {
  final line = raw.trim().split('\n').first.trim();
  if (line.isEmpty) return null;
  if (line.split(RegExp(r'\s+')).length > 2 * labels.length + 6) return null;
  final said = line.toLowerCase().replaceAll(RegExp("n['’]t"), ' not');
  bool missing(String label) => !said.contains(label.toLowerCase());
  if (labels.where(missing).length > (labels.length - 1) ~/ 2) return null;
  final words = _spacedWords(said);
  return keep.every((label) => words.contains(_spacedWords(label)))
      ? line
      : null;
}

/// Lower-case words with a space on both sides of each.
String _spacedWords(String text) {
  final notInWord = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
  return ' ${text.toLowerCase().replaceAll(notInWord, ' ').trim()} ';
}

class AiFillRequest {
  AiFillRequest({
    required this.key,
    required this.language,
    required this.words,
    required this.labels,
    required this.keep,
  });
  final String key;
  final String language;
  final String words;
  final List<String> labels;

  /// Labels the answer must not leave out: a dropped "not" says the opposite.
  final List<String> keep;

  @override
  bool operator ==(Object other) => other is AiFillRequest && other.key == key;
  @override
  int get hashCode => key.hashCode;
}

/// null: the setting is not AI, the phone cannot run it, or under two tiles.
final aiFillRequestProvider = Provider<AiFillRequest?>((ref) {
  final setting = ref.watch(
    settingsProvider.select((s) => s.valueOrNull?.sentenceFill),
  );
  if (setting != SentenceFill.ai) return null;
  if (ref.watch(aiSupportedProvider).valueOrNull != true) return null;
  final cards = ref.watch(sentenceProvider);
  final board = ref.watch(boardNotifierProvider).valueOrNull;
  if (board == null || cards.length < 2) return null;
  final language = board.activeLanguage;
  return AiFillRequest(
    key:
        '$language|${board.childGender?.name}|${cards.map((c) => c.id).join(',')}',
    language: language,
    words: plainSentence(cards, language),
    labels: [
      for (final c in cards) plainSentence([c], language),
    ],
    keep: [
      for (final c in cards)
        if (c.id == 'not' || c.id == 'no') plainSentence([c], language),
    ],
  );
});

class AiFill {
  const AiFill(this.key, this.text);
  final String key;
  final String text;
}

const aiFillPause = Duration(milliseconds: 400);

final aiFillProvider = NotifierProvider<AiFillNotifier, AiFill?>(
  AiFillNotifier.new,
);

class AiFillNotifier extends Notifier<AiFill?> {
  Timer? _pause;
  AiFillRequest? _waiting;
  bool _running = false;
  bool _loaded = false;
  int _removals = 0;
  bool _disposed = false;

  @override
  AiFill? build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _pause?.cancel();
    });
    ref.listen(aiFillRequestProvider, (_, next) {
      if (next == null) state = null;
      _schedule(next);
    });
    _schedule(ref.read(aiFillRequestProvider));
    return null;
  }

  /// The next call loads the model again, so it is marked again.
  Future<void> removeModel() async {
    _removals++;
    _loaded = false;
    await ref.read(fillModelProvider).remove();
  }

  void _schedule(AiFillRequest? request) {
    _pause?.cancel();
    _waiting = null;
    if (request == null) return;
    _pause = Timer(aiFillPause, () {
      _waiting = request;
      _drain();
    });
  }

  /// One answer at a time; only the newest waiting request runs next.
  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    while (!_disposed && _waiting != null) {
      final request = _waiting!;
      _waiting = null;
      await _answer(request);
    }
    _running = false;
  }

  Future<void> _answer(AiFillRequest request) async {
    final settings = ref.read(settingsProvider.notifier);
    // Marked until one call succeeds: a load that kills the app leaves it set.
    final loading = !_loaded;
    final removals = _removals;
    var marked = false;
    try {
      final model = ref.read(fillModelProvider);
      final prompt = fillPrompt(request.language);
      if (loading) {
        final installed = await model.isInstalled();
        if (_disposed) return;
        if (!installed) {
          // A move to a new phone brings the setting but not the model. An Off
          // picked during the check stays.
          if (ref.read(settingsProvider).valueOrNull?.sentenceFill ==
              SentenceFill.ai) {
            await settings.setAiModelMissing();
          }
          return;
        }
        marked = true;
        await settings.setAiLoading(true);
      }
      // The request can go away during the write: no load for nothing.
      if (_disposed || ref.read(aiFillRequestProvider)?.key != request.key) {
        return;
      }
      final raw = await model.answer(
        system: prompt.system,
        shots: prompt.shots,
        words: request.words,
      );
      // An answer that outlived a remove says nothing about the next load.
      _loaded = removals == _removals;
      final text = guardAnswer(raw, request.labels, keep: request.keep);
      if (text != null && ref.read(aiFillRequestProvider)?.key == request.key) {
        state = AiFill(request.key, text);
      }
    } catch (_) {
      // The line stays the plain words.
    } finally {
      if (marked && !_disposed) await settings.setAiLoading(false);
    }
  }
}
