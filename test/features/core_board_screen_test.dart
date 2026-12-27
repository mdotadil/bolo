import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/board_providers.dart';
import 'package:bolo/features/board/card_tile.dart';
import 'package:bolo/features/board/empty_slot.dart';
import 'package:bolo/features/core_board/core_board_screen.dart';
import 'package:bolo/features/core_board/core_vocab_provider.dart';
import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/features/core_board/fill_providers.dart';
import 'package:bolo/features/core_board/sentence.dart';
import 'package:bolo/services/ai_support.dart';
import 'package:bolo/services/board_store.dart';
import 'package:bolo/services/recording_player.dart';
import 'package:bolo/services/settings_store.dart';
import 'package:bolo/services/speech_service.dart';
import '../support/fakes.dart';

const _vocab = '''
{"version": 1,
 "words": [
  {"id": "i", "type": "people", "level": 1, "labels": {"en": "I"}},
  {"id": "want", "type": "action", "level": 1, "labels": {"en": "want"}},
  {"id": "go", "type": "action", "level": 1, "labels": {"en": "go", "ur": {"m": "جاتا", "f": "جاتی"}}},
  {"id": "big", "type": "describe", "level": 2, "labels": {"en": "big"}},
  {"id": "more", "type": "little", "level": 3, "labels": {"en": "more"}},
  {"id": "apple", "type": "thing", "level": 1, "labels": {"en": "apple"}}],
 "folders": [
  {"id": "food", "type": "thing", "level": 1, "labels": {"en": "food"}},
  {"id": "play", "type": "action", "level": 2, "labels": {"en": "play"}}],
 "layouts": {
  "phone": {"cols": 8, "rows": 4, "pages": {
   "home": [["i", 0, 0], ["want", 0, 1], ["go", 0, 2], ["big", 1, 0], ["more", 1, 1],
            ["folder:food", 3, 0], ["folder:play", 3, 1]],
   "food": [["home", 0, 0], ["apple", 0, 1]],
   "play": [["home", 0, 0]]}},
  "tablet": {"cols": 10, "rows": 6, "pages": {"home": [["i", 5, 9]], "food": [], "play": []}}}}
''';

String _board({
  int level = 1,
  String lang = 'en',
  String? gender,
  List<String> hidden = const [],
  List<Map<String, Object>> custom = const [],
}) => jsonEncode({
  'version': 4,
  'speechRate': 0.45,
  'activeLanguage': lang,
  'boardStyle': 'core',
  'childGender': gender,
  'coreLevel': level,
  'core': {'hiddenIds': hidden, 'customWords': custom},
  'categories': [],
});

const _rules = r'''
{"rules": [
  {"match": ["i", "want", "@action"], "say": "I want to $3"},
  {"match": ["want", "@thing"], "say": "$1 the $2"}]}
''';

Finder _tile(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(CardTile));

/// AI picked, held in memory: a real write never completes under fake time.
class _AiSettings extends SettingsStore {
  _AiSettings(super.dir);
  Settings _settings = const Settings(sentenceFill: SentenceFill.ai);
  @override
  Settings get current => _settings;
  @override
  Future<void> save(Settings settings) async => _settings = settings;
}

void main() {
  late Directory tmp;
  late FakeTts tts;
  late FakePlayer player;
  late DateTime now;
  var clips = <String>{};

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_core');
    tts = FakeTts();
    player = FakePlayer();
    now = DateTime(2026, 11, 14, 9);
    clips = {};
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(
    WidgetTester t, {
    String? board,
    String vocab = _vocab,
    Size size = const Size(800, 360),
    Future<String?> Function(String language)? rules,
    SettingsStore? settings,
    FakeFillModel? model,
    bool settle = true,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final json = board ?? _board();
    await t.pumpWidget(
      ProviderScope(
        key: UniqueKey(), // fresh container per pump
        overrides: [
          boardStoreProvider.overrideWithValue(
            BoardStore(tmp, loadDefault: () async => json),
          ),
          ttsProvider.overrideWithValue(tts),
          recordingPlayerProvider.overrideWithValue(player),
          docsDirProvider.overrideWithValue(tmp),
          settingsStoreProvider.overrideWithValue(
            settings ?? SettingsStore(tmp),
          ),
          fillRulesSourceProvider.overrideWithValue(
            rules ?? (_) async => _rules,
          ),
          speechServiceProvider.overrideWithValue(
            SpeechService(
              tts,
              player,
              docsDir: tmp,
              bundledClips: () async => clips,
            ),
          ),
          coreVocabSourceProvider.overrideWithValue(() async => vocab),
          clockProvider.overrideWithValue(() => now),
          fillModelProvider.overrideWithValue(model ?? FakeFillModel()),
          aiSupportedProvider.overrideWith((ref) async => true),
        ],
        child: const MaterialApp(home: CoreBoardScreen()),
      ),
    );
    if (settle) await t.pumpAndSettle();
  }

  List<String> sentence(WidgetTester t) => [
    for (final c in ProviderScope.containerOf(
      t.element(find.byType(CoreBoardScreen)),
    ).read(sentenceProvider))
      c.id,
  ];

  Future<void> tapText(WidgetTester t, String text) async {
    await t.tap(find.text(text));
    await t.pumpAndSettle();
  }

  int cellCount() =>
      find.byType(CardTile).evaluate().length +
      find.byType(EmptySlot).evaluate().length;

  testWidgets('words sit at their cells; ar mirrors the grid', (t) async {
    await pump(t);
    expect(
      t.getTopLeft(_tile('want')).dx,
      lessThan(t.getTopLeft(_tile('go')).dx),
    );
    expect(t.getTopLeft(_tile('want')).dy, t.getTopLeft(_tile('go')).dy);

    await pump(t, board: _board(lang: 'ar'));
    expect(
      t.getTopLeft(_tile('want')).dx,
      greaterThan(t.getTopLeft(_tile('go')).dx),
    );
  });

  testWidgets('positions never move: levels and hiding leave words in place', (
    t,
  ) async {
    final spots = <String, Set<Offset>>{'want': {}, 'go': {}, 'food': {}};
    void record() {
      for (final e in spots.entries) {
        e.value.add(t.getTopLeft(_tile(e.key)));
      }
    }

    await pump(t, board: _board(level: 1));
    expect(find.text('big'), findsNothing); // level 2 word
    expect(find.text('more'), findsNothing); // level 3 word
    expect(find.text('play'), findsNothing); // level 2 folder
    record();

    await pump(t, board: _board(level: 2));
    expect(find.text('big'), findsOneWidget);
    expect(find.text('play'), findsOneWidget);
    expect(find.text('more'), findsNothing);
    record();

    await pump(t, board: _board(level: 3));
    expect(find.text('more'), findsOneWidget);
    record();

    await pump(t, board: _board(level: 3, hidden: ['i']));
    expect(find.text('I'), findsNothing);
    record();

    for (final e in spots.entries) {
      expect(e.value, hasLength(1), reason: '${e.key} moved: ${e.value}');
    }
    expect(cellCount(), 32);
  });

  testWidgets('folder flow: open, speak a word, back home', (t) async {
    await pump(t);
    await tapText(t, 'food');
    expect(find.text('apple'), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget);
    expect(find.bySemanticsLabel('Home'), findsOneWidget);
    expect(find.text('want'), findsNothing);

    now = now.add(const Duration(milliseconds: 301));
    await tapText(t, 'apple');
    expect(tts.calls, contains('speak:apple'));
    expect(sentence(t), ['apple']);
    expect(find.text('want'), findsOneWidget); // home again
    expect(find.byIcon(Icons.home_outlined), findsNothing);

    // the home tile also returns home
    now = now.add(const Duration(milliseconds: 301));
    await tapText(t, 'food');
    now = now.add(const Duration(milliseconds: 301));
    await t.tap(find.byIcon(Icons.home_outlined));
    await t.pumpAndSettle();
    expect(find.text('want'), findsOneWidget);
    expect(sentence(t), ['apple']);
  });

  testWidgets('ghost tap: a tap within 300 ms of a page change is ignored', (
    t,
  ) async {
    await pump(t);
    final opened = now;
    await tapText(t, 'food');

    await tapText(t, 'apple');
    now = opened.add(const Duration(milliseconds: 299));
    await tapText(t, 'apple');
    expect(tts.calls.where((c) => c.startsWith('speak')), isEmpty);
    expect(sentence(t), isEmpty);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget); // still in food

    now = opened.add(const Duration(milliseconds: 301));
    await tapText(t, 'apple');
    expect(tts.calls, contains('speak:apple'));
    expect(sentence(t), ['apple']);
  });

  testWidgets('girl: f label, f clip for the word and the sentence', (t) async {
    clips = {'assets/voice/ur/go.mp3', 'assets/voice/ur/go.f.mp3'};
    tts.unavailable.add('ur-PK'); // sentence falls back to word by word
    await pump(
      t,
      board: _board(lang: 'ur', gender: 'girl'),
    );
    expect(find.text('جاتا'), findsNothing);

    await t.tap(find.text('جاتی'));
    await t.pumpAndSettle();
    expect(player.calls, contains('asset:assets/voice/ur/go.f.mp3'));
    expect(sentence(t), ['go']);

    await t.tap(find.byIcon(Icons.play_arrow_rounded));
    await t.pumpAndSettle();
    expect(player.calls, contains('assetWait:assets/voice/ur/go.f.mp3'));
  });

  testWidgets('custom photo words: slots, first free slot, en fallback', (
    t,
  ) async {
    await pump(
      t,
      board: _board(
        lang: 'ar',
        custom: [
          {
            'id': 'mango',
            'folderId': 'food',
            'labels': {'en': 'Mango'},
            'photoPath': '${tmp.path}/none.jpg',
          },
          {
            'id': 'banana',
            'folderId': 'food',
            'labels': {'en': 'Nana'},
            'photoPath': '${tmp.path}/none.jpg',
            'slots': {
              'phone': [0, 2],
            },
          },
        ],
      ),
    );
    expect(find.text('Mango'), findsNothing); // only in the food folder
    await tapText(t, 'food');
    // RTL: apple (0,1), then Nana at its slot (0,2), then Mango in the
    // first free cell (0,3).
    final apple = t.getTopLeft(_tile('apple')).dx;
    final nana = t.getTopLeft(_tile('Nana')).dx;
    final mango = t.getTopLeft(_tile('Mango')).dx;
    expect(apple, greaterThan(nana));
    expect(nana, greaterThan(mango));

    now = now.add(const Duration(milliseconds: 301));
    await tapText(t, 'Mango');
    expect(tts.calls, containsAllInOrder(['lang:en-US', 'speak:Mango']));
    expect(sentence(t), ['mango']);
  });

  testWidgets('sentence bar: speak all, delete last, clear', (t) async {
    await pump(t);
    await tapText(t, 'I');
    await tapText(t, 'want');
    await t.tap(find.byIcon(Icons.play_arrow_rounded));
    await t.pumpAndSettle();
    expect(tts.calls, contains('speak:I want'));

    await t.tap(find.byIcon(Icons.backspace_outlined));
    await t.pump();
    expect(sentence(t), ['i']);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pump();
    expect(sentence(t), isEmpty);
  });

  testWidgets('shipped vocabulary fits phone and tablet grids', (t) async {
    final real = File('assets/board/core_board.json').readAsStringSync();
    for (final size in const [Size(800, 360), Size(1280, 800)]) {
      // level 3 shows every word; an overflowing tile fails the test
      await pump(t, board: _board(level: 3), vocab: real, size: size);
      expect(find.byType(CardTile), findsWidgets);
      final symbol = find.descendant(
        of: find.byType(CardTile),
        matching: find.byType(SvgPicture),
      );
      expect(t.getSize(symbol.first).height, greaterThanOrEqualTo(24));
    }
  });

  testWidgets('ghost guard: a clock that jumps back never freezes the board', (
    t,
  ) async {
    await pump(t);
    await tapText(t, 'food');
    now = now.subtract(const Duration(hours: 1));
    await tapText(t, 'apple');
    expect(tts.calls, contains('speak:apple'));
    expect(sentence(t), ['apple']);
  });

  testWidgets('a bad stored slot falls back to the first free slot', (t) async {
    Map<String, Object> word(String id, List<int> slot) => {
      'id': id,
      'folderId': 'food',
      'labels': {'en': id},
      'photoPath': '${tmp.path}/none.jpg',
      'slots': {'phone': slot},
    };
    await pump(
      t,
      board: _board(
        custom: [
          word('Kiwi', [0, 1]), // on apple, a layout entry
          word('Plum', [4, 0]), // row 4 of a 4-row grid
          word('Fig', [0, 2]), // fine
          word('Lime', [0, 2]), // Fig already has it
        ],
      ),
    );
    await tapText(t, 'food');
    final xs = [
      for (final w in ['apple', 'Fig', 'Kiwi', 'Plum', 'Lime'])
        t.getTopLeft(_tile(w)),
    ];
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i].dy, xs[0].dy); // all on row 0
      expect(xs[i].dx, greaterThan(xs[i - 1].dx)); // cols 1..5 in this order
    }
  });

  testWidgets('restored word with only a tablet slot draws in a free cell', (
    t,
  ) async {
    await pump(
      t,
      board: _board(
        custom: [
          {
            'id': 'mango',
            'folderId': 'food',
            'labels': {'en': 'Mango'},
            'photoPath': '${tmp.path}/none.jpg',
            'slots': {
              'tablet': [0, 1],
            },
          },
        ],
      ),
    );
    await tapText(t, 'food');
    final apple = t.getTopLeft(_tile('apple'));
    final mango = t.getTopLeft(_tile('Mango'));
    expect(mango.dy, apple.dy);
    expect(mango.dx, greaterThan(apple.dx)); // (0,2), apple holds (0,1)
  });

  testWidgets('grid class waits for a real size', (t) async {
    await pump(t, size: Size.zero);
    expect(find.byType(CardTile), findsNothing);
    t.view.physicalSize = const Size(1280, 800);
    await t.pumpAndSettle();
    expect(cellCount(), 60); // tablet 10x6, not the phone grid
  });

  testWidgets('grid class is fixed at first build', (t) async {
    await pump(t);
    expect(cellCount(), 32);
    t.view.physicalSize = const Size(1280, 800);
    await t.pumpAndSettle();
    expect(cellCount(), 32); // still the 8x4 phone grid, not 10x6
    expect(find.text('I'), findsOneWidget);
  });

  group('sentence line', () {
    final lineBox = find.byKey(const ValueKey('sentence-line'));
    String line(WidgetTester t) => t
        .widget<Text>(find.descendant(of: lineBox, matching: find.byType(Text)))
        .data!;

    Future<void> tapWords(WidgetTester t) async {
      for (final w in ['I', 'want', 'go']) {
        await t.tap(_tile(w));
        await t.pumpAndSettle();
      }
    }

    Future<void> speak(WidgetTester t) async {
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await t.pumpAndSettle();
    }

    testWidgets('line follows the tiles', (t) async {
      await pump(t);
      expect(line(t), '');
      await tapWords(t);
      expect(line(t), 'I want to go');
      await t.tap(find.byIcon(Icons.backspace_outlined));
      await t.pumpAndSettle();
      expect(line(t), 'I want');
      await t.tap(find.byIcon(Icons.close_rounded));
      await t.pumpAndSettle();
      expect(line(t), '');
    });

    testWidgets('Speak says the line', (t) async {
      await pump(t);
      await tapWords(t);
      await speak(t);
      expect(tts.calls, contains('speak:I want to go'));
    });

    testWidgets('AI on, answer pending: Speak says the plain words', (t) async {
      final model = FakeFillModel();
      await pump(t, settings: _AiSettings(tmp), model: model);
      await tapWords(t);
      await t.pump(aiFillPause);
      await t.pump();
      expect(model.calls, hasLength(1));
      await speak(t);
      expect(tts.calls, contains('speak:I want go'));
    });

    testWidgets('Off: no line and plain speech', (t) async {
      File(
        '${tmp.path}/settings.json',
      ).writeAsStringSync('{"sentenceFill":"off"}');
      final store = SettingsStore(tmp);
      await t.runAsync(store.load); // as main() does before runApp
      await pump(t, settings: store, settle: false);
      for (var i = 0; i < 10; i++) {
        expect(lineBox, findsNothing, reason: 'pump $i');
        await t.pump();
      }
      expect(find.byType(CardTile), findsWidgets);
      await tapWords(t);
      await speak(t);
      expect(tts.calls, contains('speak:I want go'));
    });

    testWidgets('broken rule file: plain words', (t) async {
      await pump(t, rules: (_) async => '{not json');
      await tapWords(t);
      expect(line(t), 'I want go');
      expect(t.takeException(), isNull);
    });

    testWidgets('no rule file: plain words', (t) async {
      await pump(t, rules: (_) async => null);
      await tapWords(t);
      expect(line(t), 'I want go');
    });

    testWidgets('language change rebuilds the line', (t) async {
      await pump(t, rules: (lang) async => lang == 'en' ? _rules : null);
      await tapWords(t);
      expect(line(t), 'I want to go');
      // not awaited: the board save is real I/O and never completes here
      unawaited(
        ProviderScope.containerOf(
          t.element(find.byType(CoreBoardScreen)),
        ).read(boardNotifierProvider.notifier).setActiveLanguage('ur'),
      );
      await t.pumpAndSettle();
      expect(line(t), 'I want جاتا');
    });

    testWidgets("photo word matches its folder's type and uses its own label", (
      t,
    ) async {
      await pump(
        t,
        board: _board(
          custom: [
            {
              'id': 'ali',
              'folderId': 'food',
              'labels': {'en': 'Ali'},
              'photoPath': '${tmp.path}/none.jpg',
            },
          ],
        ),
      );
      await tapText(t, 'want');
      await tapText(t, 'food');
      now = now.add(const Duration(milliseconds: 301));
      await tapText(t, 'Ali');
      expect(line(t), 'want the Ali');
    });
  });
}
