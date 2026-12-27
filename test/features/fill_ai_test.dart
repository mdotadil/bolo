import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/board_providers.dart';
import 'package:bolo/features/core_board/core_vocab_provider.dart';
import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/features/core_board/fill_providers.dart';
import 'package:bolo/features/core_board/sentence.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/services/board_store.dart';
import 'package:bolo/services/settings_store.dart';
import '../support/fakes.dart';

const _board = '''
{"version": 4, "speechRate": 0.45, "activeLanguage": "en",
 "boardStyle": "core", "childGender": null, "coreLevel": 1,
 "core": {"hiddenIds": [], "customWords": []}, "categories": []}
''';

SymbolCard _card(String word) =>
    SymbolCard(id: word.toLowerCase(), labels: {'en': word});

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
  }) async {
    final store = SettingsStore(tmp);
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
        fillRulesSourceProvider.overrideWithValue((_) async => null),
        if (withModel) fillModelProvider.overrideWithValue(model),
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

  bool marker() => File(
    '${tmp.path}/settings.json',
  ).readAsStringSync().contains('"aiLoading":true');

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
    await pause();
    add('want');
    await pause();
    add('go');
    await pause();
    expect(model.calls, hasLength(1));
    model.complete(0, 'I.');
    await tick();
    expect(model.calls, hasLength(2));
    expect(model.calls.last.words, 'I want go');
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

  test('guardAnswer', () {
    expect(guardAnswer('I want to go.\nExtra', 3), 'I want to go.');
    expect(guardAnswer('  ', 1), isNull);
    final ten = List.filled(10, 'go').join(' ');
    expect(guardAnswer(ten, 2), ten);
    expect(guardAnswer('$ten go', 2), isNull);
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
}
