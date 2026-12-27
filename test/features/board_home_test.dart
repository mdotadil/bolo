import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/board_providers.dart';
import 'package:bolo/features/board/board_screen.dart';
import 'package:bolo/features/board_home.dart';
import 'package:bolo/features/core_board/core_board_screen.dart';
import 'package:bolo/features/core_board/core_vocab_provider.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/services/board_store.dart';
import 'package:bolo/services/recording_player.dart';
import 'package:bolo/services/settings_store.dart';
import '../support/fakes.dart';

const _vocab = '''
{"version": 1, "words": [], "folders": [],
 "layouts": {
  "phone": {"cols": 8, "rows": 4, "pages": {"home": []}},
  "tablet": {"cols": 10, "rows": 6, "pages": {"home": []}}}}
''';

String _board(String style) => jsonEncode({
  'version': 4,
  'speechRate': 0.45,
  'activeLanguage': 'en',
  'boardStyle': style,
  'categories': [
    {
      'id': 'wants',
      'names': {'en': 'Wants'},
      'cards': [
        {'id': 'eat', 'labels': {'en': 'eat'}},
      ],
    },
  ],
});

/// Test-only way to flip the style without a production setter.
class _Notifier extends BoardNotifier {
  void flip(BoardStyle s) =>
      state = AsyncData(state.requireValue.copyWith(boardStyle: s));
}

const _landscape = [
  'DeviceOrientation.landscapeLeft',
  'DeviceOrientation.landscapeRight',
];

void main() {
  late Directory tmp;
  final calls = <List<String>>[];

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_home');
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemChrome.setPreferredOrientations') {
        calls.add(List<String>.from(c.arguments as List));
      }
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    tmp.deleteSync(recursive: true);
  });

  Widget app(String style) => ProviderScope(
    overrides: [
      boardNotifierProvider.overrideWith(_Notifier.new),
      boardStoreProvider.overrideWithValue(
        BoardStore(tmp, loadDefault: () async => _board(style)),
      ),
      ttsProvider.overrideWithValue(FakeTts()),
      recordingPlayerProvider.overrideWithValue(FakePlayer()),
      docsDirProvider.overrideWithValue(tmp),
      settingsStoreProvider.overrideWithValue(SettingsStore(tmp)),
      coreVocabSourceProvider.overrideWithValue(() async => _vocab),
    ],
    child: const MaterialApp(home: BoardHome()),
  );

  void landscapeView(WidgetTester t) {
    t.view.physicalSize = const Size(800, 360);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  test('orientationsFor', () {
    expect(orientationsFor(BoardStyle.simple), [DeviceOrientation.portraitUp]);
    expect(orientationsFor(BoardStyle.core), [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  });

  testWidgets('simple board shows BoardScreen, portrait', (t) async {
    await t.pumpWidget(app('simple'));
    await t.pumpAndSettle();
    expect(find.byType(BoardScreen), findsOneWidget);
    expect(find.byType(CoreBoardScreen), findsNothing);
    expect(calls.last, ['DeviceOrientation.portraitUp']);
  });

  testWidgets('core board shows CoreBoardScreen, landscape', (t) async {
    landscapeView(t);
    await t.pumpWidget(app('core'));
    await t.pumpAndSettle();
    expect(find.byType(CoreBoardScreen), findsOneWidget);
    expect(calls.last, _landscape);
  });

  testWidgets('switching style swaps screen and orientation', (t) async {
    landscapeView(t);
    await t.pumpWidget(app('simple'));
    await t.pumpAndSettle();
    final c = ProviderScope.containerOf(t.element(find.byType(BoardHome)));
    (c.read(boardNotifierProvider.notifier) as _Notifier).flip(BoardStyle.core);
    await t.pumpAndSettle();
    expect(find.byType(CoreBoardScreen), findsOneWidget);
    expect(calls.last, _landscape);
  });
}
