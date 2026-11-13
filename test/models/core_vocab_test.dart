import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:bolo/models/grid_class.dart';
import 'package:bolo/features/core_board/core_vocab_provider.dart';

const _json = '''
{"version": 1,
 "words": [
  {"id": "go", "type": "action", "level": 1, "labels": {"en": "go", "ur": {"m": "جاتا", "f": "جاتی"}}, "symbolAsset": "assets/symbols/go.svg"},
  {"id": "apple", "type": "thing", "level": 2, "labels": {"en": "apple"}}],
 "folders": [{"id": "food", "type": "thing", "level": 1, "labels": {"en": "food"}, "symbolAsset": null}],
 "layouts": {
  "tablet": {"cols": 10, "rows": 6, "pages": {"home": [["go", 0, 2], ["folder:food", 5, 0]], "food": [["home", 0, 0], ["apple", 0, 1]]}},
  "phone": {"cols": 8, "rows": 4, "pages": {"home": [], "food": []}}}}
''';

void main() {
  final v = CoreVocab.fromJson(jsonDecode(_json) as Map<String, dynamic>);

  test('parses words, folders, layouts', () {
    expect(v.words.length, 2);
    expect(v.word('go')!.type, WordType.action);
    expect(v.word('nope'), isNull);
    expect(v.folder('food')!.labels['en'], 'food');
    final t = v.layouts[GridClass.tablet]!;
    expect((t.cols, t.rows), (10, 6));
    expect(t.pages['home']![1].ref, 'folder:food');
    expect(t.pages['food']![1].col, 1);
    expect(v.layouts[GridClass.phone]!.pages['home'], isEmpty);
  });

  test('label picks gender and falls back to en', () {
    final go = v.word('go')!;
    expect(go.label('ur', ChildGender.girl), 'جاتی');
    expect(go.label('ur', ChildGender.boy), 'جاتا');
    expect(go.label('ur', null), 'جاتا');
    expect(go.label('fr', null), 'go');
  });

  test('toCard resolves languages and passes recordings', () {
    final c = v
        .word('go')!
        .toCard(gender: ChildGender.girl, recordings: const {'en': '/a.m4a'});
    expect(c.id, 'go');
    expect(c.labels['ur'], 'جاتی');
    expect(c.labels['fr'], 'go');
    expect(c.symbolAsset, 'assets/symbols/go.svg');
    expect(c.recordings, {'en': '/a.m4a'});
  });

  test('firstFreeSlot', () {
    final food = v.layouts[GridClass.tablet]!;
    expect(firstFreeSlot(food, 'food', {}), (0, 2));
    expect(firstFreeSlot(food, 'food', {(0, 2)}), (0, 3));
    const full = GridLayout(
      cols: 1,
      rows: 2,
      pages: {
        'p': [LayoutEntry(ref: 'a', row: 0, col: 0)],
      },
    );
    expect(firstFreeSlot(full, 'p', {}), (1, 0));
    expect(firstFreeSlot(full, 'p', {(1, 0)}), isNull);
  });

  test('provider decodes the source', () async {
    final c = ProviderContainer(
      overrides: [coreVocabSourceProvider.overrideWithValue(() async => _json)],
    );
    addTearDown(c.dispose);
    expect((await c.read(coreVocabProvider.future)).words.length, 2);
  });
}
