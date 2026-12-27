import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/core_board/sentence.dart';
import 'package:bolo/features/core_board/sentence_bar.dart';
import 'package:bolo/models/board.dart';

SymbolCard c(String id, String en, [String? ar]) =>
    SymbolCard(id: id, labels: {'en': en, 'ar': ?ar});

void main() {
  test('notifier add/deleteLast/clear and cap', () {
    final k = ProviderContainer();
    addTearDown(k.dispose);
    final n = k.read(sentenceProvider.notifier);
    n.add(c('a', 'I'));
    n.add(c('b', 'want'));
    expect(k.read(sentenceProvider).map((e) => e.id), ['a', 'b']);
    n.deleteLast();
    expect(k.read(sentenceProvider).length, 1);
    n.clear();
    expect(k.read(sentenceProvider), isEmpty);
    n.deleteLast();
    for (var i = 0; i < 25; i++) {
      n.add(c('$i', 'w$i'));
    }
    expect(k.read(sentenceProvider).length, maxSentenceWords);
    expect(k.read(sentenceProvider).last.id, '19');
  });

  Widget bar(
          {String language = 'en',
          TextDirection dir = TextDirection.ltr,
          List<String>? calls}) =>
      MaterialApp(
        home: Directionality(
          textDirection: dir,
          child: Scaffold(
            body: SentenceBar(
              words: [c('a', 'I', 'انا'), c('b', 'want', 'اريد')],
              language: language,
              onSpeak: () => calls?.add('speak'),
              onDeleteLast: () => calls?.add('del'),
              onClear: () => calls?.add('clear'),
              trailing: const SizedBox(key: Key('gate')),
            ),
          ),
        ),
      );

  testWidgets('labels in order, buttons and strip fire callbacks', (t) async {
    final calls = <String>[];
    await t.pumpWidget(bar(calls: calls));
    expect(t.getTopLeft(find.text('I')).dx,
        lessThan(t.getTopLeft(find.text('want')).dx));
    expect(find.byKey(const Key('gate')), findsOneWidget);
    await t.tap(find.byIcon(Icons.play_arrow_rounded));
    await t.tap(find.byIcon(Icons.backspace_outlined));
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.tap(find.text('want'));
    expect(calls, ['speak', 'del', 'clear', 'speak']);
    expect(find.bySemanticsLabel('Speak'), findsOneWidget);
    expect(find.bySemanticsLabel('Delete last word'), findsOneWidget);
    expect(find.bySemanticsLabel('Clear'), findsOneWidget);
  });

  testWidgets('arabic labels and rtl order', (t) async {
    await t.pumpWidget(bar());
    await t.pumpWidget(bar(language: 'ar', dir: TextDirection.rtl));
    expect(find.text('انا'), findsOneWidget);
    expect(t.getTopLeft(find.text('انا')).dx,
        greaterThan(t.getTopLeft(find.text('اريد')).dx));
  });

  testWidgets('picture chips show picture and label; missing photo falls back',
      (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SentenceBar(
          words: const [
            SymbolCard(
                id: 'e',
                labels: {'en': 'eat'},
                symbolAsset: 'assets/symbols/angry.svg'),
            SymbolCard(
                id: 'p', labels: {'en': 'mum'}, photoPath: '/no/such/file.jpg'),
          ],
          language: 'en',
          onSpeak: () {},
          onDeleteLast: () {},
          onClear: () {},
          trailing: const SizedBox(),
        ),
      ),
    ));
    await t.pump();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('eat'), findsOneWidget);
    expect(find.text('mum'), findsOneWidget);
  });

  group('sentence line', () {
    Widget lineBar(String? line, {int tiles = 5}) => MaterialApp(
          home: Scaffold(
            body: Column(children: [
              SentenceBar(
                words: [for (var i = 0; i < tiles; i++) c('$i', 'w$i')],
                language: 'en',
                line: line,
                onSpeak: () {},
                onDeleteLast: () {},
                onClear: () {},
                trailing: const SizedBox(),
              ),
            ]),
          ),
        );

    double barHeight(WidgetTester t) =>
        t.getSize(find.byType(SentenceBar)).height;
    final lineBox = find.byKey(const ValueKey('sentence-line'));

    testWidgets("line null: bar is today's height", (t) async {
      await t.pumpWidget(lineBar(null));
      expect(barHeight(t), 84);
      expect(lineBox, findsNothing);
    });

    testWidgets('line set: bar is 24 taller with no tiles and with five tiles',
        (t) async {
      await t.pumpWidget(lineBar('I want to go', tiles: 0));
      expect(barHeight(t), 108);
      await t.pumpWidget(lineBar('I want to go'));
      expect(barHeight(t), 108);
    });

    testWidgets('line text shows', (t) async {
      await t.pumpWidget(lineBar('I want to go'));
      expect(
          find.descendant(of: lineBox, matching: find.text('I want to go')),
          findsOneWidget);
    });

    testWidgets('empty line still keeps its height', (t) async {
      await t.pumpWidget(lineBar('', tiles: 0));
      expect(t.getSize(lineBox).height, SentenceBar.lineHeight);
      expect(barHeight(t), 108);
    });

    testWidgets('a 20-word line does not overflow', (t) async {
      await t.pumpWidget(lineBar(List.filled(20, 'something').join(' ')));
      expect(t.takeException(), isNull);
      expect(barHeight(t), 108);
    });

    testWidgets('large system text is scaled to fit the line', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(lineBar('I want to go'));
      expect(t.takeException(), isNull);
      expect(barHeight(t), 108);
      final text = find.text('I want to go');
      final paragraph = t.renderObject<RenderParagraph>(text);
      // laid out at its full height, not cut to the box
      expect(paragraph.size.height,
          paragraph.getMaxIntrinsicHeight(double.infinity));
      expect(t.getRect(text).top, greaterThanOrEqualTo(t.getRect(lineBox).top));
      expect(t.getRect(text).bottom,
          lessThanOrEqualTo(t.getRect(lineBox).bottom));
    });
  });
}
