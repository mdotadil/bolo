import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:bolo/models/label_index.dart';

const _json = '''
{"version": 1,
 "words": [
  {"id": "go", "type": "action", "level": 1, "labels": {"en": "go", "ur": {"m": "جاتا", "f": "جاتی"}}},
  {"id": "eat", "type": "action", "level": 1, "labels": {"en": "eat"}}],
 "folders": [], "layouts": {}}
''';

void main() {
  final vocab = CoreVocab.fromJson(jsonDecode(_json) as Map<String, dynamic>);

  test('resolves simple cards, core custom words and gendered vocab words', () {
    final board = Board(
      speechRate: 0.45,
      childGender: ChildGender.girl,
      categories: [
        BoardCategory(id: 'c', names: const {'en': 'C'}, cards: [
          SymbolCard(id: 'eat', labels: const {'en': 'eat (simple)'}),
        ]),
      ],
      core: const CoreState(customWords: [
        CoreCustomWord(
            id: 'core-custom-1',
            folderId: 'home',
            labels: {'en': 'Nana'},
            photoPath: '/x.jpg'),
      ]),
    );
    final en = labelIndex(board, vocab, 'en');
    expect(en['eat'], 'eat (simple)'); // simple card wins
    expect(en['core-custom-1'], 'Nana');
    expect(en['go'], 'go');
    expect(labelIndex(board, vocab, 'ur')['go'], 'جاتی');
    expect(labelIndex(board, null, 'en').containsKey('go'), isFalse);
  });
}
