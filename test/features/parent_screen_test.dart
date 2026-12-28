import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/board_providers.dart';
import 'package:bolo/features/parent/parent_screen.dart';
import 'package:bolo/features/parent/record_sheet.dart';
import 'package:bolo/features/parent/words_screen.dart';
import 'package:bolo/features/core_board/core_vocab_provider.dart';
import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/features/parent/photo_picker.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/services/ai_support.dart';
import 'package:bolo/services/board_store.dart';
import 'package:bolo/services/recording_player.dart';
import 'package:bolo/services/settings_store.dart';
import '../support/fakes.dart';

const _json =
    '{"speechRate":0.45,"categories":[{"id":"wants","names":{"en":"Wants"},"cards":['
    '{"id":"eat","labels":{"en":"eat","ur":"کھانا","ar":"أكل"}},{"id":"drink","labels":{"en":"drink"}}]}]}';

void main() {
  late Directory tmp;
  late FakeTts tts;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_parent');
    tts = FakeTts();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Widget app({Widget home = const ParentScreen(), String json = _json}) =>
      ProviderScope(overrides: [
        boardStoreProvider.overrideWithValue(
            BoardStore(tmp, loadDefault: () async => json)),
        ttsProvider.overrideWithValue(tts),
        recordingPlayerProvider.overrideWithValue(FakePlayer()),
        docsDirProvider.overrideWithValue(tmp),
        settingsStoreProvider.overrideWithValue(SettingsStore(tmp)),
      ], child: MaterialApp(home: home));

  testWidgets('lists all cards of the category including hidden toggles',
      (tester) async {
    await tester.pumpWidget(app(home: const WordsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('eat'), findsOneWidget);
    expect(find.text('drink'), findsOneWidget);
    expect(find.byKey(const ValueKey('switch-eat')), findsOneWidget);
  });

  testWidgets('toggling a switch hides the card in board state',
      (tester) async {
    await tester.pumpWidget(app(home: const WordsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('switch-eat')));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(WordsScreen));
    final board = ProviderScope.containerOf(ctx)
        .read(boardNotifierProvider).value!;
    expect(board.categories.single.cards.first.hidden, isTrue);
  });

  // Alternates real disk waits with fake-clock pumps so the save chain
  // (fake-zone continuations + real I/O) can finish.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Board boardOf(WidgetTester tester) => ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)))
      .read(boardNotifierProvider)
      .value!;

  Finder inDialog(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

  testWidgets('Boy or Girl is on the Simple board too', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(boardOf(tester).childGender, isNull);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('gender-segments')),
        matching: find.text('Boy')));
    await settle(tester);
    expect(boardOf(tester).childGender, ChildGender.boy);
    expect(boardOf(tester).boardStyle, BoardStyle.simple);
    expect(tts.calls, contains('lang:en-US:boy'));
    expect(find.byKey(const ValueKey('gender-voice-note')), findsNothing);
  });

  testWidgets('a note says when the phone has no voice to match',
      (tester) async {
    tts.noVoice.add('en-US:boy');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gender-voice-note')), findsNothing);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('gender-segments')),
        matching: find.text('Boy')));
    await settle(tester);
    expect(
        find.text("No man's voice found for English on this phone. "
            "Bolo uses the phone's usual voice."),
        findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('gender-segments')),
        matching: find.text('Girl')));
    await settle(tester);
    expect(find.byKey(const ValueKey('gender-voice-note')), findsNothing);
  });

  testWidgets('Core words asks gender first, Girl selects core + girl',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Core words'));
    await tester.pumpAndSettle();
    expect(find.text('Is your child a boy or a girl?'), findsOneWidget);
    expect(
        find.text('Bolo uses this for the voice, and for word forms in Urdu, '
            'Arabic, French and Spanish.'),
        findsOneWidget);
    await tester.tap(inDialog('Girl'));
    await settle(tester);
    final b = boardOf(tester);
    expect(b.boardStyle, BoardStyle.core);
    expect(b.childGender, ChildGender.girl);
    expect(find.text('Level'), findsOneWidget);
    expect(find.byKey(const ValueKey('switch-eat')), findsNothing);
  });

  testWidgets('Cancel keeps Simple', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Core words'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(boardOf(tester).boardStyle, BoardStyle.simple);
    // Still the Simple board's Parent mode: no core-only controls.
    expect(find.byKey(const ValueKey('fill-segments')), findsNothing);
  });

  testWidgets('level segment changes coreLevel', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Core words'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog('Boy'));
    await settle(tester);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('level-segments')),
        matching: find.text('3')));
    await settle(tester);
    expect(boardOf(tester).coreLevel, 3);
  });

  testWidgets('rate slider exists with board value', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final slider =
        tester.widget<Slider>(find.byKey(const ValueKey('rate-slider')));
    expect(slider.value, 0.45);
  });

  // BoardStore.save()/load() do real dart:io file I/O. A plain testWidgets
  // body runs inside a FakeAsync zone, and any async chain that starts there
  // has its post-`await` continuations routed through FakeAsync's own fake
  // microtask queue -- real disk I/O never signals completion back into
  // that queue, so the awaited save inside onChangeEnd/toggleHidden would
  // never resume. `tester.runAsync` forks a zone that routes
  // scheduleMicrotask/createTimer straight to the real root zone, but only
  // for work that happens (synchronously, or via async chains kicked off)
  // *inside* its callback -- so the gesture that triggers the save, the
  // real wait for it to land, and the disk verification all have to happen
  // inside the SAME runAsync call. Calling tester.pump()/pumpAndSettle()
  // from inside that callback is a known deadlock (those drive the fake
  // clock machinery, which is exactly what this zone has escaped), so we
  // only call tester.tap() (no implicit pump) and a bare Future.delayed
  // inside runAsync, then leave it before touching the widget tree again.
  testWidgets(
      'toggle switch through widget persists to disk, verified via a fresh store',
      (tester) async {
    await tester.pumpWidget(app(home: const WordsScreen()));
    await tester.pumpAndSettle();

    final reloaded = await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('switch-eat')));
      // Give the real event loop time to actually land the disk write
      // (BoardStore.save's writeAsString + renameSync) before we read it
      // back with a fresh store instance.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final fresh = BoardStore(tmp, loadDefault: () async => _json);
      return fresh.load();
    });

    final eatCard =
        reloaded!.categories.single.cards.firstWhere((c) => c.id == 'eat');
    expect(eatCard.hidden, isTrue);
  });

  testWidgets(
      'slider onChangeEnd persists and configures speech rate exactly once',
      (tester) async {
    final tts = FakeTts();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        boardStoreProvider.overrideWithValue(
            BoardStore(tmp, loadDefault: () async => _json)),
        ttsProvider.overrideWithValue(tts),
        recordingPlayerProvider.overrideWithValue(FakePlayer()),
        docsDirProvider.overrideWithValue(tmp),
        settingsStoreProvider.overrideWithValue(SettingsStore(tmp)),
      ],
      child: const MaterialApp(home: ParentScreen()),
    ));
    await tester.pumpAndSettle();
    // build() already configured the initial rate (0.45); isolate the
    // calls made by the gesture we're about to simulate.
    tts.calls.clear();

    final slider =
        tester.widget<Slider>(find.byKey(const ValueKey('rate-slider')));

    final board = await tester.runAsync(() async {
      slider.onChanged!(0.6);
      slider.onChangeEnd!(0.6);
      // Let the real save() + TTS reconfigure land before we inspect state.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final ctx = tester.element(find.byType(ParentScreen));
      return ProviderScope.containerOf(ctx).read(boardNotifierProvider).value!;
    });

    expect(board!.speechRate, 0.6);
    expect(tts.calls.where((c) => c == 'rate:0.6').length, 1);
  });

  testWidgets('language dropdown lists all five languages, persists, re-labels',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-switch')));
    await tester.pumpAndSettle();
    for (final lang in supportedLanguages) {
      expect(find.text(languageDisplayNames[lang]!), findsWidgets,
          reason: 'dropdown missing $lang');
    }
    await tester.runAsync(() async {
      await tester.tap(find.text('العربية').last);
      await tester.pumpAndSettle();
    });
    final ctx = tester.element(find.byType(ParentScreen));
    final board =
        ProviderScope.containerOf(ctx).read(boardNotifierProvider).value!;
    expect(board.activeLanguage, 'ar');
    await tester.tap(find.byKey(const ValueKey('words-row')));
    await tester.pumpAndSettle();
    expect(find.text('أكل'), findsOneWidget); // eat's ar label from fixture
  });

  testWidgets('voice-unavailable note appears only when the active voice is missing',
      (tester) async {
    tts.unavailable.add('ar-SA'); // FakeTts set from test/support/fakes.dart
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('voice-unavailable-note')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('language-switch')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('العربية').last);
      await tester.pumpAndSettle();
    });
    expect(find.byKey(const ValueKey('voice-unavailable-note')), findsOneWidget);
    expect(find.textContaining('العربية voice not available'), findsOneWidget);
  });

  testWidgets('all cards are listed flat, in category order', (tester) async {
    await tester.pumpWidget(app(home: const WordsScreen()));
    await tester.pumpAndSettle();
    final eatY = tester.getTopLeft(find.byKey(const ValueKey('row-eat'))).dy;
    final drinkY =
        tester.getTopLeft(find.byKey(const ValueKey('row-drink'))).dy;
    expect(eatY, lessThan(drinkY));
  });

  testWidgets('Parent mode has a Words row that opens the words',
      (tester) async {
    // With the screen reader's tree on: the Maestro flows find both by id.
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('row-eat')), findsNothing);
    final row = tester.getSemantics(find.byKey(const ValueKey('words-row')));
    expect(row.identifier, 'words-row');
    expect(row.label, contains('Words'));
    await tester.tap(find.byKey(const ValueKey('words-row')));
    await tester.pumpAndSettle();
    expect(
        tester
            .getSemantics(find.byKey(const ValueKey('word-search')))
            .identifier,
        'word-search');
    expect(find.byKey(const ValueKey('row-eat')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('search finds a card in any category, in English or the board '
      'language', (tester) async {
    const twoCategories =
        '{"speechRate":0.45,"activeLanguage":"ur","categories":['
        '{"id":"wants","names":{"en":"Wants"},"cards":['
        '{"id":"eat","labels":{"en":"eat","ur":"کھانا"}},'
        '{"id":"drink","labels":{"en":"drink"}}]},'
        '{"id":"play","names":{"en":"Play"},"cards":['
        '{"id":"ball","labels":{"en":"ball","ur":"گیند"}}]}]}';
    Future<void> search(String text) async {
      await tester.enterText(find.byKey(const ValueKey('word-search')), text);
      await tester.pumpAndSettle();
    }

    await tester
        .pumpWidget(app(home: const WordsScreen(), json: twoCategories));
    await tester.pumpAndSettle();
    // No search: the picked category, to reorder, as before.
    expect(find.byKey(const ValueKey('row-eat')), findsOneWidget);
    expect(find.byKey(const ValueKey('row-ball')), findsNothing);
    expect(find.byType(ReorderableListView), findsOneWidget);

    await search('BAL');
    expect(find.byKey(const ValueKey('row-ball')), findsOneWidget);
    expect(find.byKey(const ValueKey('row-eat')), findsNothing);
    expect(find.text('Play'), findsOneWidget); // its category heads it
    expect(find.byType(ReorderableListView), findsNothing);

    await search('کھا');
    expect(find.byKey(const ValueKey('row-eat')), findsOneWidget);
    expect(find.byKey(const ValueKey('row-ball')), findsNothing);

    await search('zzz');
    expect(find.text('No words match.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('word-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('No words match.'), findsNothing);
    expect(find.byKey(const ValueKey('row-drink')), findsOneWidget);
  });

  group('core words', () {
    const coreBoard =
        '{"speechRate":0.45,"boardStyle":"core","childGender":"boy",'
        '"core":{"customWords":[{"id":"mango","folderId":"food",'
        '"labels":{"en":"Mango"},"photoPath":"none.jpg"}]},'
        '"categories":[{"id":"wants","names":{"en":"Wants"},"cards":['
        '{"id":"eat","labels":{"en":"eat"}}]}]}';
    const vocab = '''
{"words":[
 {"id":"eat","type":"action","level":1,"labels":{"en":"eat"}},
 {"id":"go","type":"action","level":1,"labels":{"en":"go"}}],
 "folders":[
  {"id":"food","type":"thing","level":1,"labels":{"en":"food"}},
  {"id":"tiny","type":"thing","level":1,"labels":{"en":"tiny"}}],
 "layouts":{
  "phone":{"cols":2,"rows":1,"pages":{"home":[["eat",0,0],["go",0,1]],
    "food":[["home",0,0]],"tiny":[["home",0,0],["folder:food",0,1]]}},
  "tablet":{"cols":2,"rows":1,"pages":{"home":[["eat",0,0],["go",0,1]],
    "food":[["home",0,0]],"tiny":[["home",0,0],["folder:food",0,1]]}}}}
''';

    Widget coreApp({Widget home = const ParentScreen()}) =>
        ProviderScope(overrides: [
          boardStoreProvider.overrideWithValue(
              BoardStore(tmp, loadDefault: () async => coreBoard)),
          ttsProvider.overrideWithValue(tts),
          recordingPlayerProvider.overrideWithValue(FakePlayer()),
          docsDirProvider.overrideWithValue(tmp),
          settingsStoreProvider.overrideWithValue(SettingsStore(tmp)),
          coreVocabSourceProvider.overrideWithValue(() async => vocab),
          photoPickerProvider.overrideWithValue(_Picker()),
        ], child: MaterialApp(home: home));

    testWidgets('lists words by group; switch hides on the core board',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(coreApp(home: const WordsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('food'), findsOneWidget);
      expect(find.byKey(const ValueKey('row-go')), findsOneWidget);
      expect(find.byKey(const ValueKey('row-mango')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('switch-go')));
      await tester.pump();
      expect(boardOf(tester).core.hiddenIds, {'go'});
    });

    testWidgets('search keeps only the groups with a match', (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(coreApp(home: const WordsScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('word-search')), 'mang');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('row-mango')), findsOneWidget);
      expect(find.byKey(const ValueKey('row-go')), findsNothing);
      expect(find.text('food'), findsOneWidget);
      expect(find.text('Home'), findsNothing);
      expect(find.byKey(const ValueKey('add-core-word')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('word-search')), '');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-core-word')), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('whole sentences control shows on the core board',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fill-segments')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(coreApp());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fill-segments')), findsOneWidget);
    });

    testWidgets('picking Off saves it', (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(coreApp());
      await tester.pumpAndSettle();
      final saved = await tester.runAsync(() async {
        await tester.tap(find.descendant(
            of: find.byKey(const ValueKey('fill-segments')),
            matching: find.text('Off')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return File('${tmp.path}/settings.json').readAsString();
      });
      expect(saved, contains('"sentenceFill":"off"'));
    });

    group('AI', () {
      late FakeFillModel model;
      late SettingsStore store;
      setUp(() => model = FakeFillModel()..installed = false);
      const failed = 'Download failed. Try again on fast Wi-Fi. '
          'Whole sentences is unchanged.';

      Future<void> open(
        WidgetTester tester, {
        Future<bool> Function()? supported,
        Settings settings = const Settings(),
      }) async {
        tester.view.physicalSize = const Size(800, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        store = SettingsStore(tmp);
        await tester.runAsync(() => store.save(settings));
        await tester.pumpWidget(ProviderScope(overrides: [
          boardStoreProvider.overrideWithValue(
              BoardStore(tmp, loadDefault: () async => coreBoard)),
          ttsProvider.overrideWithValue(tts),
          recordingPlayerProvider.overrideWithValue(FakePlayer()),
          docsDirProvider.overrideWithValue(tmp),
          settingsStoreProvider.overrideWithValue(store),
          coreVocabSourceProvider.overrideWithValue(() async => vocab),
          aiSupportedProvider
              .overrideWith((ref) => (supported ?? () async => true)()),
          fillModelProvider.overrideWithValue(model),
        ], child: const MaterialApp(home: ParentScreen())));
        await tester.pumpAndSettle();
      }

      Future<void> tapAi(WidgetTester tester) async {
        await tester.tap(find.descendant(
            of: find.byKey(const ValueKey('fill-segments')),
            matching: find.text('AI')));
        await settle(tester);
      }

      Future<void> tapText(WidgetTester tester, String text) async {
        await tester.tap(find.text(text));
        await settle(tester);
      }

      String saved() => File('${tmp.path}/settings.json').readAsStringSync();

      testWidgets('AI is greyed out on an unsupported phone', (tester) async {
        await open(tester, supported: () async => false);
        await tapAi(tester);
        expect(find.text('Download the AI model?'), findsNothing);
        expect(saved(), contains('"sentenceFill":"rules"'));
        expect(find.text('AI needs a newer phone.'), findsOneWidget);
      });

      testWidgets('AI is greyed out when the support check fails',
          (tester) async {
        await open(tester, supported: () async => throw Exception('channel'));
        await tapAi(tester);
        expect(find.text('Download the AI model?'), findsNothing);
        expect(saved(), contains('"sentenceFill":"rules"'));
        expect(find.text('AI needs a newer phone.'), findsOneWidget);
      });

      testWidgets('a saved AI on an unsupported phone shows Rules',
          (tester) async {
        await open(tester,
            supported: () async => false,
            settings: const Settings(sentenceFill: SentenceFill.ai));
        expect(
            tester
                .widget<SegmentedButton<SentenceFill>>(
                    find.byKey(const ValueKey('fill-segments')))
                .selected,
            {SentenceFill.rules});
        expect(saved(), contains('"sentenceFill":"ai"'));
        await tapText(tester, 'Rules');
        expect(find.text('Download the AI model?'), findsNothing);
      });

      testWidgets('first pick asks before downloading', (tester) async {
        await open(tester);
        await tapAi(tester);
        expect(find.text('Download the AI model?'), findsOneWidget);
        expect(
            find.text('About 600 MB to download. It uses about 1.2 GB of '
                'space. Wi-Fi recommended.'),
            findsOneWidget);
        expect(model.installs, 0);
      });

      testWidgets('a model in the app is set up, not downloaded',
          (tester) async {
        model.bundled = true;
        model.installFails = true;
        await open(tester);
        await tapAi(tester);
        expect(find.text('Set up the AI model?'), findsOneWidget);
        expect(find.textContaining('download'), findsNothing);
        await tapText(tester, 'Set up');
        expect(model.installs, 1);
        expect(find.textContaining('Could not set up the AI model'),
            findsOneWidget);
        expect(find.textContaining('Download failed'), findsNothing);
      });

      // Android copies the model out of the app; an iPhone uses it in place.
      for (final (platform, space) in [
        (TargetPlatform.android, '1.2 GB'),
        (TargetPlatform.iOS, '0.6 GB'),
      ]) {
        testWidgets('set-up names $space on $platform', (tester) async {
          model.bundled = true;
          await open(tester);
          await tapAi(tester);
          expect(
              find.text('The model is already in the app. Setting it up '
                  'uses about $space of space.'),
              findsOneWidget);
        }, variant: TargetPlatformVariant.only(platform));
      }

      testWidgets('download success switches to AI', (tester) async {
        model.installGate = Completer<void>();
        await open(tester);
        await tapAi(tester);
        await tapText(tester, 'Download');
        expect(find.byKey(const ValueKey('ai-download-progress')),
            findsOneWidget);
        model.installGate!.complete();
        await settle(tester);
        await tester.pumpAndSettle(); // the installed check runs again
        expect(find.byType(AlertDialog), findsNothing);
        expect(saved(), contains('"sentenceFill":"ai"'));
        expect(find.byKey(const ValueKey('ai-remove')), findsOneWidget);
      });

      testWidgets('download failure leaves the setting', (tester) async {
        model.installFails = true;
        await open(tester);
        await tapAi(tester);
        await tapText(tester, 'Download');
        expect(find.byType(AlertDialog), findsNothing);
        expect(saved(), contains('"sentenceFill":"rules"'));
        expect(find.text(failed), findsOneWidget);
        await tester.pump(const Duration(seconds: 30));
        expect(find.text(failed), findsOneWidget);
        await tapText(tester, 'Off');
        expect(find.text(failed), findsNothing);
      });

      testWidgets('trying AI again clears the failed note', (tester) async {
        model.installFails = true;
        await open(tester);
        await tapAi(tester);
        await tapText(tester, 'Download');
        expect(find.text(failed), findsOneWidget);
        await tapAi(tester);
        expect(find.text('Download the AI model?'), findsOneWidget);
        expect(find.text(failed), findsNothing);
      });

      testWidgets('cancel leaves the setting', (tester) async {
        await open(tester);
        await tapAi(tester);
        await tapText(tester, 'Cancel');
        expect(model.installs, 0);
        expect(model.cancels, 0);
        expect(saved(), contains('"sentenceFill":"rules"'));
      });

      testWidgets('cancel part way leaves the setting', (tester) async {
        model.installGate = Completer<void>();
        await open(tester);
        await tapAi(tester);
        await tapText(tester, 'Download');
        await tapText(tester, 'Cancel');
        expect(model.cancels, 1);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(ParentScreen), findsOneWidget);
        expect(saved(), contains('"sentenceFill":"rules"'));
        expect(find.textContaining('Download failed'), findsNothing);
      });

      testWidgets('already installed: no dialog', (tester) async {
        model.installed = true;
        await open(tester);
        await tapAi(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(saved(), contains('"sentenceFill":"ai"'));
      });

      testWidgets('AI picked but not installed: tapping AI asks again',
          (tester) async {
        await open(tester,
            settings: const Settings(sentenceFill: SentenceFill.ai));
        await tapAi(tester);
        expect(find.text('Download the AI model?'), findsOneWidget);
      });

      testWidgets('remove deletes and goes back to Rules', (tester) async {
        model.installed = true;
        await open(tester,
            settings: const Settings(sentenceFill: SentenceFill.ai));
        await tester.tap(find.byKey(const ValueKey('ai-remove')));
        await settle(tester);
        await tester.pumpAndSettle(); // the installed check runs again
        expect(model.removes, 1);
        expect(saved(), contains('"sentenceFill":"rules"'));
        expect(find.byKey(const ValueKey('ai-remove')), findsNothing);
      });

      testWidgets('the missing-model note shows once', (tester) async {
        const note = 'The AI model is not on this phone, so Whole sentences '
            'is back on Rules.';
        await open(tester, settings: const Settings(aiModelMissing: true));
        expect(find.text(note), findsOneWidget);
        await tapText(tester, 'OK');
        expect(find.text(note), findsNothing);
        expect(saved(), contains('"aiModelMissing":false'));
      });

      testWidgets('the fell-back note shows once', (tester) async {
        const note =
            'AI stopped the app last time, so Whole sentences is back on Rules.';
        await open(tester, settings: const Settings(aiFellBack: true));
        expect(find.text(note), findsOneWidget);
        await tapText(tester, 'OK');
        expect(find.text(note), findsNothing);
        expect(saved(), contains('"aiFellBack":false'));
      });
    });

    testWidgets('record sheet for a core word has no label fields',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(coreApp(home: const WordsScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mic-mango')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rec-start-en')), findsOneWidget);
      expect(find.byKey(const ValueKey('rec-label-en')), findsNothing);
    });

    testWidgets('tablet lists only folders its layout has', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const split = '''
{"words":[{"id":"go","type":"action","level":1,"labels":{"en":"go"}},
 {"id":"big","type":"describe","level":2,"labels":{"en":"big"}}],
 "folders":[{"id":"more","type":"little","level":2,"labels":{"en":"more words"}}],
 "layouts":{
  "phone":{"cols":2,"rows":1,"pages":{"home":[["go",0,0],["folder:more",0,1]],
    "more":[["home",0,0],["big",0,1]]}},
  "tablet":{"cols":3,"rows":1,"pages":{"home":[["go",0,0],["big",0,1]]}}}}
''';
      await tester.pumpWidget(ProviderScope(overrides: [
        boardStoreProvider.overrideWithValue(
            BoardStore(tmp, loadDefault: () async => coreBoard)),
        ttsProvider.overrideWithValue(tts),
        recordingPlayerProvider.overrideWithValue(FakePlayer()),
        docsDirProvider.overrideWithValue(tmp),
        settingsStoreProvider.overrideWithValue(SettingsStore(tmp)),
        coreVocabSourceProvider.overrideWithValue(() async => split),
        photoPickerProvider.overrideWithValue(_Picker()),
      ], child: const MaterialApp(home: WordsScreen())));
      await tester.pumpAndSettle();
      expect(find.text('more words'), findsNothing);
      final home = tester.getTopLeft(find.text('Home')).dy;
      expect(tester.getTopLeft(find.byKey(const ValueKey('row-big'))).dy,
          greaterThan(home));
      await tester.tap(find.byKey(const ValueKey('add-core-word')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pick-folder-more')), findsNothing);
    });

    testWidgets('full folder says so and saves nothing', (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(coreApp(home: const WordsScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('add-core-word')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pick-folder-tiny')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('add-card-label')), 'Kiwi');
      await tester.tap(find.byKey(const ValueKey('add-card-gallery')));
      await tester.pumpAndSettle();
      expect(find.text('This folder is full.'), findsOneWidget);
      expect(File('${tmp.path}/photos/fake.jpg').existsSync(), isFalse);
      expect(boardOf(tester).core.customWords.length, 1);
    });
  });
}

class _Picker implements PhotoPicker {
  @override
  Future<String?> pickPhoto(
          {required bool fromCamera, required Directory saveDir}) async =>
      (File('${saveDir.path}/fake.jpg')..writeAsBytesSync([1])).path;
}
