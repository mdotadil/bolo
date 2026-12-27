import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/board_providers.dart';
import 'package:bolo/features/core_board/core_vocab_provider.dart';
import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/features/core_board/fill_providers.dart';
import 'package:bolo/features/core_board/sentence.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/services/ai_support.dart';
import 'package:bolo/services/board_store.dart';
import 'package:bolo/services/settings_store.dart';
import '../support/fakes.dart';

const _board = '''
{"version": 4, "speechRate": 0.45, "activeLanguage": "en",
 "boardStyle": "core", "childGender": null, "coreLevel": 1,
 "core": {"hiddenIds": [], "customWords": []}, "categories": []}
''';

SymbolCard _card(String word) =>
    SymbolCard(id: word.toLowerCase(), labels: {'en': word, 'es': '$word-es'});

const _rules =
    '{"rules": [{"match": ["i", "want", "go"], "say": "I want to go"}]}';

/// No disk, so no test here waits on one.
class _MemoryStore extends SettingsStore {
  _MemoryStore(super.dir);
  Settings? _settings;
  @override
  Settings? get current => _settings;
  @override
  Future<void> save(Settings settings) async => _settings = settings;
}

/// Holds the marker write open, so the request can change under it.
class _SlowMarkerStore extends _MemoryStore {
  _SlowMarkerStore(super.dir);
  final release = Completer<void>();
  @override
  Future<void> save(Settings settings) async {
    if (settings.aiLoading) await release.future;
    await super.save(settings);
  }
}

class _RecordingStore extends _MemoryStore {
  _RecordingStore(super.dir);
  final saves = <Settings>[];
  @override
  Future<void> save(Settings settings) {
    saves.add(settings);
    return super.save(settings);
  }
}

void main() {
  late Directory tmp;
  late FakeFillModel model;
  late ProviderContainer container;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_fill_ai');
    model = FakeFillModel();
  });
  tearDown(() {
    container.dispose();
    tmp.deleteSync(recursive: true);
  });

  Future<void> start({
    SentenceFill fill = SentenceFill.ai,
    bool withModel = true,
    SettingsStore? settings,
    String? rules,
    Future<bool> Function()? supported,
  }) async {
    final store = settings ?? _MemoryStore(tmp);
    await store.save(Settings(sentenceFill: fill));
    container = ProviderContainer(
      overrides: [
        boardStoreProvider.overrideWithValue(
          BoardStore(tmp, loadDefault: () async => _board),
        ),
        settingsStoreProvider.overrideWithValue(store),
        coreVocabSourceProvider.overrideWithValue(
          () async => '{"words": [], "folders": [], "layouts": {}}',
        ),
        fillRulesSourceProvider.overrideWithValue((_) async => rules),
        if (withModel) fillModelProvider.overrideWithValue(model),
        aiSupportedProvider.overrideWith(
          (ref) => (supported ?? () async => true)(),
        ),
      ],
    );
    await container.read(settingsProvider.future);
    await container.read(boardNotifierProvider.future);
    container.listen(fillLineProvider, (_, _) {});
  }

  void add(String word) =>
      container.read(sentenceProvider.notifier).add(_card(word));

  void addAll() => ['I', 'want', 'go'].forEach(add);

  String? line() => container.read(fillLineProvider);

  Future<void> tick([Duration d = const Duration(milliseconds: 30)]) =>
      Future<void>.delayed(d);

  /// Past the typing pause, so a waiting request has reached the model.
  Future<void> pause() => tick(aiFillPause + const Duration(milliseconds: 150));

  Settings saved() => container.read(settingsStoreProvider).current!;

  bool marker() => saved().aiLoading;

  test('before the answer the line is the plain words', () async {
    await start();
    addAll();
    await tick();
    expect(line(), 'I want go');
  });

  test('the answer replaces the line', () async {
    await start();
    addAll();
    await pause();
    expect(model.calls.single.words, 'I want go');
    model.complete(0, 'I want to go.');
    await tick();
    expect(line(), 'I want to go.');
  });

  test('a stale answer is dropped', () async {
    await start();
    addAll();
    await pause();
    add('park');
    await tick();
    model.complete(0, 'I want to go.');
    await tick();
    expect(line(), 'I want go park');
  });

  test('a failing model gives plain words', () async {
    model.fail = true;
    await start();
    addAll();
    await pause();
    expect(model.calls, hasLength(1));
    expect(line(), 'I want go');
    expect(container.read(settingsProvider).value!.aiLoading, isFalse);
    expect(marker(), isFalse);
  });

  test('the guard rejects a long answer', () async {
    await start();
    add('I');
    add('go');
    await pause();
    model.complete(0, List.filled(11, 'go').join(' '));
    await tick();
    expect(line(), 'I go');
  });

  test('setting not AI: the model is never called', () async {
    await start(fill: SentenceFill.rules);
    addAll();
    await pause();
    expect(model.calls, isEmpty);
  });

  test('setting not AI: no model provider is needed', () async {
    await start(fill: SentenceFill.rules, withModel: false);
    addAll();
    await pause();
    expect(line(), 'I want go');
    expect(container.exists(fillModelProvider), isFalse);
  });

  test('one answer at a time', () async {
    await start();
    add('I');
    add('need');
    await pause();
    add('want');
    await pause();
    add('go');
    await pause();
    expect(model.calls, hasLength(1));
    model.complete(0, 'I.');
    await tick();
    expect(model.calls, hasLength(2));
    expect(model.calls.last.words, 'I need want go');
  });

  test('the marker is set during the first load and cleared after', () async {
    await start();
    addAll();
    await pause();
    expect(marker(), isTrue);
    model.complete(0, 'I want to go.');
    await tick();
    expect(marker(), isFalse);
    add('park');
    await pause();
    expect(model.calls, hasLength(2));
    expect(marker(), isFalse);
  });

  test('the marker is on the disk before the model is called', () async {
    await start(settings: SettingsStore(tmp));
    addAll();
    for (var i = 0; i < 200 && model.calls.isEmpty; i++) {
      await tick(const Duration(milliseconds: 50));
    }
    expect(model.calls, hasLength(1));
    expect(
      File('${tmp.path}/settings.json').readAsStringSync(),
      contains('"aiLoading":true'),
    );
  });

  test('model not on the phone: Rules, a note, no marker, no call', () async {
    model.installed = false;
    final store = _RecordingStore(tmp);
    await start(settings: store, rules: _rules);
    addAll();
    await pause();
    expect(model.calls, isEmpty);
    expect(saved().sentenceFill, SentenceFill.rules);
    expect(saved().aiModelMissing, isTrue);
    expect(store.saves.where((s) => s.aiLoading), isEmpty);
    expect(line(), 'I want to go');
  });

  test('a failed model check: plain words, nothing saved', () async {
    model.checkFails = true;
    final store = _RecordingStore(tmp);
    await start(settings: store, rules: _rules);
    addAll();
    await pause();
    expect(model.calls, isEmpty);
    expect(line(), 'I want go');
    expect(store.saves, hasLength(1)); // start's own
  });

  test('Off picked during the model check stays Off', () async {
    model.installed = false;
    model.checkGate = Completer<void>();
    await start();
    addAll();
    await pause();
    await container
        .read(settingsProvider.notifier)
        .setSentenceFill(SentenceFill.off);
    model.checkGate!.complete();
    await tick();
    expect(saved().sentenceFill, SentenceFill.off);
    expect(saved().aiModelMissing, isFalse);
  });

  test('after a remove the next first call sets the marker again', () async {
    await start();
    addAll();
    await pause();
    model.complete(0, 'I want to go.');
    await tick();
    await container.read(aiFillProvider.notifier).removeModel();
    expect(model.removes, 1);
    await model.install((_) {});
    add('park');
    await pause();
    expect(marker(), isTrue);
  });

  Future<void> setFill(SentenceFill value) =>
      container.read(settingsProvider.notifier).setSentenceFill(value);

  test('leaving AI in flight: the line follows the rules', () async {
    await start(rules: _rules);
    addAll();
    await pause();
    await setFill(SentenceFill.rules);
    await tick();
    expect(line(), 'I want to go');
    model.complete(0, 'I want to go.');
    await tick();
    expect(line(), 'I want to go');
  });

  test('clearing the bar in flight drops the late answer', () async {
    await start();
    addAll();
    await pause();
    container.read(sentenceProvider.notifier).clear();
    await tick();
    expect(line(), '');
    model.complete(0, 'I want to go.');
    await tick();
    expect(line(), '');
  });

  test('clearing the bar after an answer empties the line', () async {
    await start();
    addAll();
    await pause();
    model.complete(0, 'I want to go.');
    await tick();
    container.read(sentenceProvider.notifier).clear();
    await tick();
    expect(line(), '');
  });

  test('a language change in flight asks again in that language', () async {
    await start();
    addAll();
    await pause();
    await container
        .read(boardNotifierProvider.notifier)
        .setActiveLanguage('es');
    await tick();
    model.complete(0, 'I want to go.');
    await pause();
    expect(line(), 'I-es want-es go-es');
    expect(model.calls, hasLength(2));
    expect(model.calls.last.system, contains('Spanish'));
    expect(model.calls.last.words, 'I-es want-es go-es');
  });

  test('disposed while the first call is pending: no error later', () async {
    await start();
    addAll();
    await pause();
    container.dispose();
    model.complete(0, 'I want to go.');
    await tick();
  });

  test('the request went away during the marker write: no call', () async {
    final store = _SlowMarkerStore(tmp);
    await start(settings: store);
    addAll();
    await pause();
    container.read(sentenceProvider.notifier).clear();
    await tick();
    store.release.complete();
    await tick();
    expect(model.calls, isEmpty);
    expect(marker(), isFalse);
  });

  test('guardAnswer', () {
    final park = ['I', 'want', 'go', 'park'];
    expect(
      guardAnswer('I want to go to the park.\nExtra', park),
      'I want to go to the park.',
    );
    final milk = ['I', 'not', 'want', 'milk'];
    expect(
      guardAnswer("I don't want milk.", milk, keep: ['not']),
      "I don't want milk.",
    );
    expect(
      guardAnswer('I don’t want milk.', milk, keep: ['not']),
      'I don’t want milk.',
    );
    expect(guardAnswer('I want milk.', milk, keep: ['not']), isNull);
    expect(guardAnswer('Where is the ball?', ['where', 'mom']), isNull);
    expect(
      guardAnswer('Mom says she is going home.', ['where', 'mom']),
      isNull,
    );
    expect(
      guardAnswer('Je veux aller au parc.', [
        'moi',
        'je veux',
        'aller',
        'parc',
      ]),
      'Je veux aller au parc.',
    );
    expect(guardAnswer('  ', ['go']), isNull);
    final ten = List.filled(10, 'go').join(' ');
    expect(guardAnswer(ten, ['go', 'go']), ten);
    expect(guardAnswer('$ten go', ['go', 'go']), isNull);
  });

  test('guardAnswer keeps "not" and "no" as whole words', () {
    const no = {'no', 'not', 'مو', 'لا'};
    String? guard(List<String> labels, String answer) =>
        guardAnswer(answer, labels, keep: labels.where(no.contains));

    for (final (labels, answer) in [
      (['yo', 'no', 'quiero', 'plátano'], 'Yo quiero un plátano.'),
      (['أنا', 'مو', 'أريد', 'موز'], 'أنا أريد موز.'),
      (['لا', 'شوكولاتة'], 'أريد شوكولاتة.'),
      (['no', 'go', 'now'], 'Go now.'),
      (['I', 'no', 'want', 'go', 'now'], 'I want to go now.'),
    ]) {
      expect(guard(labels, answer), isNull, reason: answer);
    }
    for (final (labels, answer) in [
      (['I', 'not', 'want', 'milk'], "I don't want milk."),
      (['I', 'not', 'want', 'milk'], 'I do not want milk.'),
      (['yo', 'no', 'quiero', 'leche'], 'Yo no quiero leche.'),
      (['أنا', 'مو', 'أريد', 'موز'], 'أنا مو أريد موز.'),
    ]) {
      expect(guard(labels, answer), answer);
    }
  });

  test('a dropped "not" leaves the plain words', () async {
    await start();
    ['I', 'not', 'want', 'milk'].forEach(add);
    await pause();
    model.complete(0, 'I want milk.');
    await tick();
    expect(line(), 'I not want milk');
  });

  test('one tile: no AI request', () async {
    await start();
    add('I');
    await pause();
    expect(model.calls, isEmpty);
    expect(line(), 'I');
  });

  test('AI on an unsupported phone: rules, and no request', () async {
    await start(rules: _rules, supported: () async => false);
    addAll();
    await pause();
    expect(line(), 'I want to go');
    expect(model.calls, isEmpty);
    expect(
      container.read(settingsProvider).value!.sentenceFill,
      SentenceFill.ai,
    );
  });

  test('AI with a failed support check: rules, and no request', () async {
    await start(rules: _rules, supported: () async => throw Exception('no'));
    addAll();
    await pause();
    expect(line(), 'I want to go');
    expect(model.calls, isEmpty);
  });

  test('fillPrompt', () {
    expect(
      fillPrompt('en').system,
      'A child taps picture-board words. Turn the words into one short, '
      "natural sentence in English. Keep every word's meaning. Add only "
      'small grammar words. Do not add new ideas. Reply with the sentence '
      'only.',
    );
    for (final language in ['en', 'ur', 'ar', 'fr', 'es']) {
      expect(fillPrompt(language).shots, hasLength(3), reason: language);
    }
  });

  test('fillPrompt examples are the tested ones (spec appendix)', () {
    expect(fillPrompt('en').shots, [
      ('I want drink juice', 'I want to drink juice.'),
      ('you happy', 'You are happy.'),
      ('where ball', 'Where is the ball?'),
    ]);
    expect(fillPrompt('ur').shots, [
      ('میں چاہیے پانی', 'مجھے پانی چاہیے۔'),
      ('آپ خوش', 'آپ خوش ہیں۔'),
      ('کہاں گیند', 'گیند کہاں ہے؟'),
    ]);
    expect(fillPrompt('ar').shots, [
      ('أنا أريد شرب عصير', 'أنا أريد أن أشرب عصيرًا.'),
      ('أنت سعيد', 'أنت سعيد.'),
      ('أين كرة', 'أين الكرة؟'),
    ]);
  });
}
