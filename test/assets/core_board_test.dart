import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:bolo/models/grid_class.dart';

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

const _folderIds = {
  'food', 'drinks', 'places', 'people', 'school',
  'feelings', 'body', 'play', 'time', 'more-words',
};

const _size = {GridClass.tablet: (10, 6), GridClass.phone: (8, 4)};

const _homeLevelCounts = {
  GridClass.tablet: [25, 40, 60],
  GridClass.phone: [18, 24, 32],
};

const _levelOneFolders = {
  'folder:food', 'folder:drinks', 'folder:body', 'folder:play', 'folder:people',
};

// Body needs at level 1: a child must be able to say these from day one.
const _levelOneBodyWords = ['toilet', 'hurts', 'sick'];

const _sharedIds = [
  'eat', 'drink', 'water', 'more', 'all-done', 'play', 'help', 'stop',
  'toilet', 'happy', 'sad', 'angry', 'scared', 'tired', 'outside',
  'ball', 'book', 'music', 'tv',
];

const _topWords = [
  'i', 'want', 'go', 'more', 'stop', 'help',
  'not', 'yes', 'no', 'like', 'you', 'that',
];

void main() {
  final vocab = CoreVocab.fromJson(_read('assets/board/core_board.json'));
  final simple = Board.fromJson(_read('assets/board/default_board.json'));

  int levelOf(String ref) => ref.startsWith('folder:')
      ? vocab.folder(ref.substring(7))!.level
      : vocab.word(ref)!.level;

  test('parses: 180-230 unique words, the 9 folders plus more-words', () {
    expect(vocab.words.length, inInclusiveRange(180, 230));
    final ids = vocab.words.map((w) => w.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'word ids must be unique');
    expect(vocab.folders.map((f) => f.id).toSet(), _folderIds);
    for (final w in vocab.words) {
      expect(w.level, inInclusiveRange(1, 3), reason: w.id);
      expect(w.id, isNot('home'), reason: '"home" is the home button ref');
    }
    for (final f in vocab.folders) {
      expect(f.level, inInclusiveRange(1, 3), reason: f.id);
    }
  });

  test('every word and folder has all 5 languages; gender forms are complete',
      () {
    for (final w in vocab.words) {
      for (final lang in supportedLanguages) {
        final v = w.labels[lang];
        expect(v, isNotNull, reason: '${w.id} [$lang] missing');
        if (v is String) {
          expect(v.trim(), isNotEmpty, reason: '${w.id} [$lang]');
          continue;
        }
        expect(lang, isNot('en'), reason: '${w.id}: English is never gendered');
        final m = v as Map;
        expect(m.keys.toSet(), {'m', 'f'}, reason: '${w.id} [$lang]');
        expect((m['m'] as String).trim(), isNotEmpty, reason: '${w.id} [$lang] m');
        expect((m['f'] as String).trim(), isNotEmpty, reason: '${w.id} [$lang] f');
        expect(m['m'], isNot(m['f']), reason: '${w.id} [$lang] same m and f');
        expect(w.label(lang, ChildGender.girl), m['f']);
        expect(w.label(lang, ChildGender.boy), m['m']);
      }
    }
    for (final f in vocab.folders) {
      for (final lang in supportedLanguages) {
        expect(f.labels[lang]?.trim(), isNotEmpty, reason: '${f.id} [$lang]');
      }
    }
  });

  for (final grid in GridClass.values) {
    group('${grid.name} layout', () {
      final layout = vocab.layouts[grid]!;
      final home = layout.pages['home']!;

      test('size, bounds, one entry per cell, refs resolve', () {
        expect((layout.cols, layout.rows), _size[grid]);
        for (final page in layout.pages.entries) {
          final cells = <(int, int)>{};
          for (final e in page.value) {
            final at = '${page.key} ${e.ref} (${e.row},${e.col})';
            expect(e.row, inInclusiveRange(0, layout.rows - 1), reason: at);
            expect(e.col, inInclusiveRange(0, layout.cols - 1), reason: at);
            expect(cells.add((e.row, e.col)), isTrue, reason: 'shared cell: $at');
            if (e.ref == 'home') {
              expect(page.key, isNot('home'), reason: at);
            } else if (e.ref.startsWith('folder:')) {
              expect(vocab.folder(e.ref.substring(7)), isNotNull, reason: at);
            } else {
              expect(vocab.word(e.ref), isNotNull, reason: at);
            }
          }
        }
      });

      test('folder pages: home at (0,0), reachable from home, more-words phone only',
          () {
        final folderPages = layout.pages.keys.where((k) => k != 'home').toSet();
        final homeFolders = {
          for (final e in home)
            if (e.ref.startsWith('folder:')) e.ref.substring(7),
        };
        expect(homeFolders, folderPages);
        expect(
          folderPages,
          grid == GridClass.phone
              ? _folderIds
              : _folderIds.difference({'more-words'}),
        );
        for (final id in folderPages) {
          final first = layout.pages[id]!
              .where((e) => e.row == 0 && e.col == 0)
              .map((e) => e.ref);
          expect(first, ['home'], reason: id);
        }
      });

      test('every word sits in exactly one spot', () {
        final placed = [
          for (final page in layout.pages.values)
            for (final e in page)
              if (e.ref != 'home' && !e.ref.startsWith('folder:')) e.ref,
        ];
        expect(placed.toSet().length, placed.length,
            reason: 'a word placed twice has two motor plans');
        expect(placed.toSet(), vocab.words.map((w) => w.id).toSet());
      });

      test('home level counts', () {
        for (var n = 1; n <= 3; n++) {
          expect(home.where((e) => levelOf(e.ref) <= n).length,
              _homeLevelCounts[grid]![n - 1],
              reason: 'level $n');
        }
        // all-done sits on both homes too; it is level 1 by controller ruling.
        for (final id in [..._topWords, 'all-done']) {
          expect(home.map((e) => e.ref), contains(id), reason: id);
          expect(vocab.word(id)!.level, 1, reason: id);
        }
        expect(
          {
            for (final e in home)
              if (e.ref.startsWith('folder:') && levelOf(e.ref) == 1) e.ref,
          },
          _levelOneFolders,
        );
      });

      test('toilet, it hurts and I feel sick are level 1 in the body folder',
          () {
        final body = layout.pages['body']!.map((e) => e.ref);
        for (final id in _levelOneBodyWords) {
          expect(body, contains(id), reason: id);
          expect(vocab.word(id)!.level, 1, reason: id);
        }
      });
    });
  }

  test('words shared with the Simple board keep its id and exact labels', () {
    for (final id in _sharedIds) {
      expect(vocab.word(id), isNotNull, reason: '$id must stay a shared id');
    }
    var shared = 0;
    for (final card in simple.categories.expand((c) => c.cards)) {
      final w = vocab.word(card.id);
      if (w == null) continue;
      shared++;
      for (final lang in supportedLanguages) {
        // A female form may be added on top; the default form stays the
        // Simple board's label so recordings and tap counts mean the same.
        expect(w.label(lang, null), card.labels[lang],
            reason: '${card.id} [$lang]');
      }
    }
    expect(shared, greaterThan(20));
  });

  test('every symbolAsset exists on disk', () {
    for (final w in vocab.words) {
      if (w.symbolAsset == null) continue;
      expect(File(w.symbolAsset!).existsSync(), isTrue, reason: w.symbolAsset);
    }
    for (final f in vocab.folders) {
      if (f.symbolAsset == null) continue;
      expect(File(f.symbolAsset!).existsSync(), isTrue, reason: f.symbolAsset);
    }
  });

  test('core words have pictures: 120+, every thing word, every folder', () {
    expect(vocab.words.where((w) => w.symbolAsset != null).length,
        greaterThanOrEqualTo(120));
    // Mulberry has no fitting picture for these; word-on-colour instead.
    const noPicture = {'lassi', 'hide-and-seek', 'mosque', 'ice'};
    for (final w in vocab.words
        .where((w) => w.type == WordType.thing && !noPicture.contains(w.id))) {
      expect(w.symbolAsset, isNotNull, reason: w.id);
    }
    for (final f in vocab.folders) {
      expect(f.symbolAsset, 'assets/symbols/folder-${f.id}.svg', reason: f.id);
    }
  });
}
