import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/board_providers.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:bolo/models/grid_class.dart';
import 'package:bolo/services/board_store.dart';
import 'package:bolo/services/recording_player.dart';
import 'package:bolo/services/speech_service.dart';
import '../support/fakes.dart';

const _defaultJson =
    '{"speechRate":0.45,"categories":[{"id":"wants","names":{"en":"Wants"},"cards":['
    '{"id":"eat","labels":{"en":"eat"},"symbolAsset":"assets/symbols/eat.svg"},'
    '{"id":"drink","labels":{"en":"drink"},"symbolAsset":"assets/symbols/drink.svg"}]}]}';

const _threeCardJson =
    '{"speechRate":0.45,"categories":[{"id":"wants","names":{"en":"Wants"},"cards":['
    '{"id":"a","labels":{"en":"a"},"symbolAsset":"assets/symbols/eat.svg"},'
    '{"id":"b","labels":{"en":"b"},"symbolAsset":"assets/symbols/drink.svg"},'
    '{"id":"c","labels":{"en":"c"},"symbolAsset":"assets/symbols/drink.svg"}]}]}';

/// Simulates a platform TTS channel that has no engine/voice installed.
class ThrowingTts implements Tts {
  @override
  Future<void> init() async => throw StateError('no TTS engine available');
  @override
  Future<void> setSpeechRate(double rate) async =>
      throw StateError('no TTS engine available');
  @override
  Future<void> stop() async => throw StateError('no TTS engine available');
  @override
  Future<void> speak(String text) async =>
      throw StateError('no TTS engine available');
  @override
  Future<void> speakAndWait(String text) async =>
      throw StateError('no TTS engine available');
  @override
  Future<void> setLanguage(String tag, {ChildGender? gender}) async =>
      throw StateError('no TTS engine available');
  @override
  Future<bool> isLanguageAvailable(String tag) async =>
      throw StateError('no TTS engine available');
  @override
  Future<bool> hasVoice(String tag, ChildGender gender) async =>
      throw StateError('no TTS engine available');
}

void main() {
  late Directory tmp;
  late ProviderContainer container;
  late FakeTts tts;
  late BoardStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_prov');
    tts = FakeTts();
    store = BoardStore(tmp, loadDefault: () async => _defaultJson);
    container = ProviderContainer(overrides: [
      boardStoreProvider.overrideWithValue(store),
      ttsProvider.overrideWithValue(tts),
      recordingPlayerProvider.overrideWithValue(FakePlayer()),
      docsDirProvider.overrideWithValue(tmp),
    ]);
  });
  tearDown(() {
    container.dispose();
    tmp.deleteSync(recursive: true);
  });

  test('build loads board and configures speech with its rate', () async {
    final board = await container.read(boardNotifierProvider.future);
    expect(board.categories.single.cards.length, 2);
    expect(tts.calls, ['init', 'rate:0.45', 'lang:en-US']);
  });

  test('toggleHidden flips the flag and persists', () async {
    await container.read(boardNotifierProvider.future);
    final notifier = container.read(boardNotifierProvider.notifier);
    await notifier.toggleHidden('eat');
    expect(container.read(boardNotifierProvider).value!
        .categories.single.cards.first.hidden, isTrue);
    // persisted: a fresh store sees it
    final reloaded = await BoardStore(tmp, loadDefault: () async => _defaultJson).load();
    expect(reloaded.categories.single.cards.first.hidden, isTrue);
  });

  test('reorderCard moves a card within its category (down)', () async {
    await container.read(boardNotifierProvider.future);
    // onReorderItem passes adjusted newIndex: drag 0 down past 1 → newIndex=1
    await container.read(boardNotifierProvider.notifier).reorderCard('wants', 0, 1);
    final ids = container.read(boardNotifierProvider).value!
        .categories.single.cards.map((c) => c.id).toList();
    expect(ids, ['drink', 'eat']);
  });

  test('reorderCard moves a card up within its category', () async {
    final threeContainer = ProviderContainer(overrides: [
      boardStoreProvider.overrideWithValue(
          BoardStore(tmp, loadDefault: () async => _threeCardJson)),
      ttsProvider.overrideWithValue(tts),
      recordingPlayerProvider.overrideWithValue(FakePlayer()),
      docsDirProvider.overrideWithValue(tmp),
    ]);
    await threeContainer.read(boardNotifierProvider.future);
    // Starting with [a, b, c], move c up to position 0
    await threeContainer.read(boardNotifierProvider.notifier).reorderCard('wants', 2, 0);
    final ids = threeContainer.read(boardNotifierProvider).value!
        .categories.single.cards.map((c) => c.id).toList();
    expect(ids, ['c', 'a', 'b']);
    threeContainer.dispose();
  });

  test('reorderCard moves a card down past two others', () async {
    final threeContainer = ProviderContainer(overrides: [
      boardStoreProvider.overrideWithValue(
          BoardStore(tmp, loadDefault: () async => _threeCardJson)),
      ttsProvider.overrideWithValue(tts),
      recordingPlayerProvider.overrideWithValue(FakePlayer()),
      docsDirProvider.overrideWithValue(tmp),
    ]);
    await threeContainer.read(boardNotifierProvider.future);
    // Starting with [a, b, c], move a down to the end → newIndex=2 (end of list after removal)
    await threeContainer.read(boardNotifierProvider.notifier).reorderCard('wants', 0, 2);
    final ids = threeContainer.read(boardNotifierProvider).value!
        .categories.single.cards.map((c) => c.id).toList();
    expect(ids, ['b', 'c', 'a']);
    threeContainer.dispose();
  });

  test('addCustomCard appends a photo card', () async {
    await container.read(boardNotifierProvider.future);
    await container.read(boardNotifierProvider.notifier).addCustomCard(
        categoryId: 'wants', label: 'blanket', photoPath: '/p/b.jpg');
    final card = container.read(boardNotifierProvider).value!
        .categories.single.cards.last;
    expect(card.labels['en'], 'blanket');
    expect(card.photoPath, '/p/b.jpg');
    expect(card.symbolAsset, isNull);
  });

  test('setSpeechRate persists and reconfigures speech', () async {
    await container.read(boardNotifierProvider.future);
    await container.read(boardNotifierProvider.notifier).setSpeechRate(0.6);
    expect(container.read(boardNotifierProvider).value!.speechRate, 0.6);
    expect(tts.calls, containsAllInOrder(['rate:0.6', 'lang:en-US']));
  });

  test('build still returns the board when TTS init throws', () async {
    final throwingContainer = ProviderContainer(overrides: [
      boardStoreProvider.overrideWithValue(
          BoardStore(tmp, loadDefault: () async => _defaultJson)),
      ttsProvider.overrideWithValue(ThrowingTts()),
      recordingPlayerProvider.overrideWithValue(FakePlayer()),
      docsDirProvider.overrideWithValue(tmp),
    ]);
    final board = await throwingContainer.read(boardNotifierProvider.future);
    expect(board.categories.single.cards.length, 2);
    expect(
        throwingContainer.read(boardNotifierProvider), isA<AsyncData<Board>>());
    throwingContainer.dispose();
  });

  test('setActiveLanguage persists and reconfigures speech', () async {
    final n = container.read(boardNotifierProvider.notifier);
    await container.read(boardNotifierProvider.future);
    tts.calls.clear();
    await n.setActiveLanguage('ur');
    expect(container.read(boardNotifierProvider).value!.activeLanguage, 'ur');
    expect(tts.calls, contains('lang:ur-PK'));
    final reloaded = await store.load();
    expect(reloaded.activeLanguage, 'ur');
  });

  test('boy or girl sets the voice at once, and again after a restart',
      () async {
    final n = container.read(boardNotifierProvider.notifier);
    await container.read(boardNotifierProvider.future);
    tts.calls.clear();
    await n.setChildGender(ChildGender.boy);
    expect(tts.calls, contains('lang:en-US:boy'));

    container.invalidate(boardNotifierProvider);
    tts.calls.clear();
    await container.read(boardNotifierProvider.future);
    expect(tts.calls, contains('lang:en-US:boy'));
  });

  test('core board setters persist and clamp level', () async {
    final n = container.read(boardNotifierProvider.notifier);
    await container.read(boardNotifierProvider.future);
    await n.setBoardStyle(BoardStyle.core);
    await n.setChildGender(ChildGender.girl);
    await n.setCoreLevel(5);
    final reloaded = await store.load();
    expect(reloaded.boardStyle, BoardStyle.core);
    expect(reloaded.childGender, ChildGender.girl);
    expect(reloaded.coreLevel, 3);
    await n.setCoreLevel(2);
    expect((await store.load()).coreLevel, 2);
  });

  test('setRecording/removeRecording reach any card in the category', () async {
    final n = container.read(boardNotifierProvider.notifier);
    await container.read(boardNotifierProvider.future);
    await n.setRecording('eat', 'ur', 'recordings/eat_ur.m4a');
    await n.setRecording('drink', 'en', 'recordings/drink_en.m4a');
    var board = container.read(boardNotifierProvider).value!;
    expect(board.categories.first.cards.firstWhere((c) => c.id == 'eat')
        .recordings['ur'], 'recordings/eat_ur.m4a');
    expect(board.categories.first.cards.firstWhere((c) => c.id == 'drink')
        .recordings['en'], 'recordings/drink_en.m4a');
    await n.removeRecording('eat', 'ur');
    board = container.read(boardNotifierProvider).value!;
    expect(board.categories.first.cards.firstWhere((c) => c.id == 'eat')
        .recordings, isEmpty);
  });

  group('core parent mode', () {
    final vocab = CoreVocab.fromJson({
      'words': [],
      'folders': [],
      'layouts': {
        'phone': {
          'cols': 3,
          'rows': 1,
          'pages': {
            'food': [
              ['home', 0, 0]
            ]
          }
        },
      },
    });

    test('recording a shared id lands on the Simple card, core-only in core',
        () async {
      final n = container.read(boardNotifierProvider.notifier);
      await container.read(boardNotifierProvider.future);
      await n.setRecording('eat', 'en', 'recordings/eat_en.m4a');
      await n.setRecording('go', 'en', 'recordings/go_en.m4a');
      var b = container.read(boardNotifierProvider).value!;
      expect(b.categories.first.cards.first.recordings['en'],
          'recordings/eat_en.m4a');
      expect(b.core.recordings.containsKey('eat'), isFalse);
      expect(b.core.recordings['go'], {'en': 'recordings/go_en.m4a'});
      expect((await store.load()).core.recordings['go'], isNotEmpty);
      await n.removeRecording('go', 'en');
      b = container.read(boardNotifierProvider).value!;
      expect(b.recordingsFor('go'), isEmpty);
    });

    test('toggleCoreHidden flips', () async {
      final n = container.read(boardNotifierProvider.notifier);
      await container.read(boardNotifierProvider.future);
      await n.toggleCoreHidden('go');
      expect(container.read(boardNotifierProvider).value!.core.hiddenIds,
          {'go'});
      await n.toggleCoreHidden('go');
      expect(container.read(boardNotifierProvider).value!.core.hiddenIds,
          isEmpty);
    });

    test('addCoreCustomWord takes first free cell, false when full', () async {
      final n = container.read(boardNotifierProvider.notifier);
      await container.read(boardNotifierProvider.future);
      Future<bool> add(String l) => n.addCoreCustomWord(
          folderId: 'food',
          label: l,
          photoPath: 'p.jpg',
          grid: GridClass.phone,
          vocab: vocab);
      expect(await add('Mango'), isTrue);
      expect(await add('Fig'), isTrue);
      expect(await add('Plum'), isFalse); // cells 0,1 and 0,2 used, 0,0 entry
      final w = container.read(boardNotifierProvider).value!.core.customWords;
      expect(w.map((e) => e.labels['en']), ['Mango', 'Fig']);
      expect(w[0].slots[GridClass.phone], (0, 1));
      expect(w[1].slots[GridClass.phone], (0, 2));
      expect(w[0].id, startsWith('custom-'));
    });

    test('addCoreCustomWord does not steal a restored slotless word cell',
        () async {
      final seeded = await store.load();
      await store.save(seeded.copyWith(
          core: const CoreState(customWords: [
        CoreCustomWord(
            id: 'old',
            folderId: 'food',
            labels: {'en': 'Old'},
            photoPath: 'p.jpg',
            slots: {GridClass.tablet: (0, 1)})
      ])));
      final n = container.read(boardNotifierProvider.notifier);
      await container.read(boardNotifierProvider.future);
      await n.addCoreCustomWord(
          folderId: 'food',
          label: 'New',
          photoPath: 'p.jpg',
          grid: GridClass.phone,
          vocab: vocab);
      final w = container.read(boardNotifierProvider).value!.core.customWords;
      expect(w.last.slots[GridClass.phone], (0, 2)); // Old draws at (0,1)
    });
  });

  test('setCustomLabels updates both languages', () async {
    final n = container.read(boardNotifierProvider.notifier);
    await container.read(boardNotifierProvider.future);
    await n.setCustomLabels('eat', ur: 'کھانا کھانا');
    final board = container.read(boardNotifierProvider).value!;
    final eat = board.categories.first.cards.firstWhere((c) => c.id == 'eat');
    expect(eat.labels['ur'], 'کھانا کھانا');
    expect(eat.labels['en'], 'eat'); // untouched
  });

  test('speakAndCount speaks and buffers a usage tap', () async {
    final n = container.read(boardNotifierProvider.notifier);
    await container.read(boardNotifierProvider.future);
    final eat = container.read(boardNotifierProvider).value!
        .categories.first.cards.firstWhere((c) => c.id == 'eat');
    await n.speakAndCount(eat);
    expect(tts.calls.any((c) => c.startsWith('speak:')), isTrue);
    final usage = container.read(usageStoreProvider);
    await usage.flush();
    expect((await usage.load()).perCard['eat']!.count, 1);
  });
}
