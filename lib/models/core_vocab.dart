import 'board.dart';
import 'grid_class.dart';

enum WordType { people, action, describe, thing, social, question, little }

WordType _type(Object? name) => WordType.values.byName(name as String);

class CoreWord {
  final String id;
  final WordType type;
  final int level;

  /// Each value is a `String` or `{"m": String, "f": String}`.
  final Map<String, Object> labels;
  final String? symbolAsset;

  const CoreWord({
    required this.id,
    required this.type,
    required this.level,
    required this.labels,
    this.symbolAsset,
  });

  factory CoreWord.fromJson(Map<String, dynamic> j) => CoreWord(
    id: j['id'] as String,
    type: _type(j['type']),
    level: j['level'] as int,
    labels: Map<String, Object>.from(j['labels'] as Map),
    symbolAsset: j['symbolAsset'] as String?,
  );

  String label(String language, ChildGender? gender) {
    final v = labels[language] ?? labels['en']!;
    if (v is String) return v;
    final m = v as Map;
    return (gender == ChildGender.girl ? m['f'] : m['m']) as String;
  }

  SymbolCard toCard({
    ChildGender? gender,
    Map<String, String> recordings = const {},
  }) => SymbolCard(
    id: id,
    labels: {for (final l in supportedLanguages) l: label(l, gender)},
    symbolAsset: symbolAsset,
    recordings: recordings,
  );
}

class CoreFolder {
  final String id;
  final WordType type;
  final int level;
  final Map<String, String> labels;
  final String? symbolAsset;

  const CoreFolder({
    required this.id,
    required this.type,
    required this.level,
    required this.labels,
    this.symbolAsset,
  });

  factory CoreFolder.fromJson(Map<String, dynamic> j) => CoreFolder(
    id: j['id'] as String,
    type: _type(j['type']),
    level: j['level'] as int,
    labels: Map<String, String>.from(j['labels'] as Map),
    symbolAsset: j['symbolAsset'] as String?,
  );
}

class LayoutEntry {
  /// A word id, `folder:<folderId>`, or `home`.
  final String ref;
  final int row;
  final int col;

  const LayoutEntry({required this.ref, required this.row, required this.col});

  factory LayoutEntry.fromJson(List<dynamic> j) =>
      LayoutEntry(ref: j[0] as String, row: j[1] as int, col: j[2] as int);
}

class GridLayout {
  final int cols;
  final int rows;
  final Map<String, List<LayoutEntry>> pages;

  const GridLayout({
    required this.cols,
    required this.rows,
    required this.pages,
  });

  factory GridLayout.fromJson(Map<String, dynamic> j) => GridLayout(
    cols: j['cols'] as int,
    rows: j['rows'] as int,
    pages: {
      for (final e in (j['pages'] as Map).entries)
        e.key as String: [
          for (final x in e.value as List)
            LayoutEntry.fromJson(x as List<dynamic>),
        ],
    },
  );
}

class CoreVocab {
  final List<CoreWord> words;
  final List<CoreFolder> folders;
  final Map<GridClass, GridLayout> layouts;

  const CoreVocab({
    required this.words,
    required this.folders,
    required this.layouts,
  });

  factory CoreVocab.fromJson(Map<String, dynamic> j) => CoreVocab(
    words: [
      for (final w in j['words'] as List)
        CoreWord.fromJson(w as Map<String, dynamic>),
    ],
    folders: [
      for (final f in j['folders'] as List)
        CoreFolder.fromJson(f as Map<String, dynamic>),
    ],
    layouts: {
      for (final e in (j['layouts'] as Map).entries)
        GridClass.values.byName(e.key as String): GridLayout.fromJson(
          e.value as Map<String, dynamic>,
        ),
    },
  );

  CoreWord? word(String id) => words.cast<CoreWord?>().firstWhere(
    (w) => w!.id == id,
    orElse: () => null,
  );

  CoreFolder? folder(String id) => folders.cast<CoreFolder?>().firstWhere(
    (f) => f!.id == id,
    orElse: () => null,
  );
}

/// First free cell, row-major from (0,0), skipping the page's entries and [taken].
(int, int)? firstFreeSlot(
  GridLayout layout,
  String pageId,
  Set<(int, int)> taken,
) {
  final used = {
    ...taken,
    for (final e in layout.pages[pageId] ?? const <LayoutEntry>[])
      (e.row, e.col),
  };
  for (var r = 0; r < layout.rows; r++) {
    for (var c = 0; c < layout.cols; c++) {
      if (!used.contains((r, c))) return (r, c);
    }
  }
  return null;
}

/// Where each custom word of [pageId] is drawn on [grid]: its stored slot if
/// valid (on the grid, not a layout entry, not already used), otherwise the
/// first free cell in creation order. Words that do not fit are left out.
/// The board screen and the notifier both use this, so they never disagree.
List<(CoreCustomWord, (int, int))> placeCustomWords(
  GridLayout layout,
  String pageId,
  GridClass grid,
  Iterable<CoreCustomWord> words,
) {
  final entries = {
    for (final e in layout.pages[pageId] ?? const <LayoutEntry>[])
      (e.row, e.col),
  };
  final taken = <(int, int)>{};
  final placed = <(CoreCustomWord, (int, int))>[];
  final slotless = <CoreCustomWord>[];
  for (final w in words.where((w) => w.folderId == pageId)) {
    final s = w.slots[grid];
    if (s != null &&
        s.$1 >= 0 &&
        s.$1 < layout.rows &&
        s.$2 >= 0 &&
        s.$2 < layout.cols &&
        !entries.contains(s) &&
        taken.add(s)) {
      placed.add((w, s));
    } else {
      slotless.add(w);
    }
  }
  for (final w in slotless) {
    final s = firstFreeSlot(layout, pageId, taken);
    if (s == null) break; // page full
    taken.add(s);
    placed.add((w, s));
  }
  return placed;
}
