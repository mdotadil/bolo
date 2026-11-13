import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/board/card_tile.dart';
import 'package:bolo/features/board/empty_slot.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:bolo/theme.dart';

double _contrast(Color a, Color b) {
  final l1 = a.computeLuminance(), l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2, lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  final card = SymbolCard(id: 'go', labels: const {'en': 'go'});

  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  test('every word-type colour has 4.5:1 contrast with the text colour', () {
    expect(BoloTheme.wordType.keys.toSet(), WordType.values.toSet());
    for (final e in BoloTheme.wordType.entries) {
      expect(_contrast(e.value, BoloTheme.text), greaterThanOrEqualTo(4.5),
          reason: '${e.key}');
    }
  });

  testWidgets('text-only card shows its label, no image', (tester) async {
    await tester
        .pumpWidget(host(CardTile(card: card, language: 'en', onTap: () {})));
    expect(find.text('go'), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
    final text = tester.widget<Text>(find.text('go'));
    expect(text.style!.fontSize, 24);
    expect(text.maxLines, 2);
  });

  testWidgets('fill colour is the tile background', (tester) async {
    final fill = BoloTheme.wordType[WordType.action]!;
    await tester.pumpWidget(
        host(CardTile(card: card, language: 'en', onTap: () {}, fill: fill)));
    final box =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    expect((box.decoration as BoxDecoration).color, fill);
  });

  testWidgets('compact: 4 px padding, 16 sp text-only, 14 sp picture label',
      (tester) async {
    await tester.pumpWidget(host(
        CardTile(card: card, language: 'en', onTap: () {}, compact: true)));
    expect(tester.widget<Text>(find.text('go')).style!.fontSize, 16);
    expect(tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).padding,
        const EdgeInsetsDirectional.all(4));
    await tester.pumpWidget(host(CardTile(
        card: const SymbolCard(
            id: 'go',
            labels: {'en': 'go'},
            symbolAsset: 'assets/symbols/angry.svg'),
        language: 'en',
        onTap: () {},
        compact: true)));
    expect(tester.widget<Text>(find.text('go')).style!.fontSize, 14);
  });

  testWidgets('EmptySlot has no GestureDetector', (tester) async {
    await tester.pumpWidget(host(const EmptySlot()));
    expect(find.byType(GestureDetector), findsNothing);
  });
}
