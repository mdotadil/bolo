import 'grid_class.dart';

/// The closed set of board languages, in parent-UI order. SINGLE SOURCE OF
/// TRUTH: the language dropdown, record-sheet rows, the TTS tag map, and the
/// migration merge all derive from this list. Adding a language later means
/// adding it here + a `_ttsTag` entry + a `languageDisplayNames` entry +
/// default-board labels; nothing else.
const supportedLanguages = ['en', 'ur', 'ar', 'fr', 'es'];

class SymbolCard {
  final String id;
  final Map<String, String> labels;
  final String? symbolAsset;
  final String? photoPath;
  final bool hidden;
  final Map<String, String> recordings;

  const SymbolCard({
    required this.id,
    required this.labels,
    this.symbolAsset,
    this.photoPath,
    this.hidden = false,
    this.recordings = const {},
  });

  SymbolCard copyWith(
          {bool? hidden,
          Map<String, String>? recordings,
          Map<String, String>? labels}) =>
      SymbolCard(
        id: id,
        labels: labels ?? this.labels,
        symbolAsset: symbolAsset,
        photoPath: photoPath,
        hidden: hidden ?? this.hidden,
        recordings: recordings ?? this.recordings,
      );

  factory SymbolCard.fromJson(Map<String, dynamic> json) => SymbolCard(
        id: json['id'] as String,
        labels: Map<String, String>.from(json['labels'] as Map),
        symbolAsset: json['symbolAsset'] as String?,
        photoPath: json['photoPath'] as String?,
        hidden: json['hidden'] as bool? ?? false,
        recordings: json['recordings'] == null
            ? const {}
            : Map<String, String>.from(json['recordings'] as Map),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'labels': labels,
        if (symbolAsset != null) 'symbolAsset': symbolAsset,
        if (photoPath != null) 'photoPath': photoPath,
        if (hidden) 'hidden': hidden,
        if (recordings.isNotEmpty) 'recordings': recordings,
      };
}

class BoardCategory {
  final String id;
  final Map<String, String> names;
  final List<SymbolCard> cards;

  const BoardCategory(
      {required this.id, required this.names, required this.cards});

  BoardCategory copyWith({List<SymbolCard>? cards}) =>
      BoardCategory(id: id, names: names, cards: cards ?? this.cards);

  factory BoardCategory.fromJson(Map<String, dynamic> json) => BoardCategory(
        id: json['id'] as String,
        names: Map<String, String>.from(json['names'] as Map),
        cards: (json['cards'] as List)
            .map((c) => SymbolCard.fromJson(c as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'names': names,
        'cards': cards.map((c) => c.toJson()).toList(),
      };
}

enum BoardStyle { simple, core }

enum ChildGender { boy, girl }

class CoreCustomWord {
  final String id;
  final String folderId;
  final Map<String, String> labels;
  final String photoPath;
  final Map<GridClass, (int, int)> slots;

  const CoreCustomWord({
    required this.id,
    required this.folderId,
    required this.labels,
    required this.photoPath,
    this.slots = const {},
  });

  CoreCustomWord copyWith(
          {String? photoPath, Map<GridClass, (int, int)>? slots}) =>
      CoreCustomWord(
        id: id,
        folderId: folderId,
        labels: labels,
        photoPath: photoPath ?? this.photoPath,
        slots: slots ?? this.slots,
      );

  factory CoreCustomWord.fromJson(Map<String, dynamic> json) => CoreCustomWord(
        id: json['id'] as String,
        folderId: json['folderId'] as String,
        labels: Map<String, String>.from(json['labels'] as Map),
        photoPath: json['photoPath'] as String,
        slots: {
          for (final e in ((json['slots'] as Map?) ?? const {}).entries)
            GridClass.values.byName(e.key as String): (
              (e.value as List)[0] as int,
              (e.value as List)[1] as int,
            ),
        },
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'folderId': folderId,
        'labels': labels,
        'photoPath': photoPath,
        'slots': {
          for (final e in slots.entries) e.key.name: [e.value.$1, e.value.$2],
        },
      };
}

class CoreState {
  final Set<String> hiddenIds;
  final List<CoreCustomWord> customWords;
  final Map<String, Map<String, String>> recordings;

  const CoreState({
    this.hiddenIds = const {},
    this.customWords = const [],
    this.recordings = const {},
  });

  static const empty = CoreState();

  CoreState copyWith(
          {Set<String>? hiddenIds,
          List<CoreCustomWord>? customWords,
          Map<String, Map<String, String>>? recordings}) =>
      CoreState(
        hiddenIds: hiddenIds ?? this.hiddenIds,
        customWords: customWords ?? this.customWords,
        recordings: recordings ?? this.recordings,
      );

  factory CoreState.fromJson(Map<String, dynamic> json) => CoreState(
        hiddenIds: {
          ...((json['hiddenIds'] as List?) ?? const []).cast<String>()
        },
        customWords: [
          for (final w in (json['customWords'] as List?) ?? const [])
            CoreCustomWord.fromJson(w as Map<String, dynamic>),
        ],
        recordings: {
          for (final e in ((json['recordings'] as Map?) ?? const {}).entries)
            e.key as String: Map<String, String>.from(e.value as Map),
        },
      );

  Map<String, dynamic> toJson() => {
        'hiddenIds': hiddenIds.toList(),
        'customWords': customWords.map((w) => w.toJson()).toList(),
        'recordings': recordings,
      };
}

class Board {
  static const currentVersion = 4;

  final int version;
  final double speechRate;
  final String activeLanguage;
  final List<BoardCategory> categories;
  final BoardStyle boardStyle;
  final ChildGender? childGender; // null = never asked
  final int coreLevel;
  final CoreState core;

  const Board({
    required this.speechRate,
    required this.categories,
    this.version = currentVersion,
    this.activeLanguage = 'en',
    this.boardStyle = BoardStyle.simple,
    this.childGender,
    this.coreLevel = 1,
    this.core = CoreState.empty,
  });

  Map<String, String> recordingsFor(String id) {
    for (final cat in categories) {
      for (final c in cat.cards) {
        if (c.id == id) return c.recordings;
      }
    }
    return core.recordings[id] ?? const {};
  }

  Board copyWith(
          {double? speechRate,
          List<BoardCategory>? categories,
          String? activeLanguage,
          BoardStyle? boardStyle,
          ChildGender? childGender, // never reset to null
          int? coreLevel,
          CoreState? core}) =>
      Board(
        version: currentVersion,
        speechRate: speechRate ?? this.speechRate,
        activeLanguage: activeLanguage ?? this.activeLanguage,
        categories: categories ?? this.categories,
        boardStyle: boardStyle ?? this.boardStyle,
        childGender: childGender ?? this.childGender,
        coreLevel: coreLevel ?? this.coreLevel,
        core: core ?? this.core,
      );

  factory Board.fromJson(Map<String, dynamic> json) => Board(
        version: currentVersion,
        speechRate: ((json['speechRate'] as num?)?.toDouble() ?? 0.45)
            .clamp(0.3, 0.7)
            .toDouble(),
        activeLanguage: json['activeLanguage'] as String? ?? 'en',
        categories: (json['categories'] as List)
            .map((c) => BoardCategory.fromJson(c as Map<String, dynamic>))
            .toList(),
        boardStyle: json['boardStyle'] == null
            ? BoardStyle.simple
            : BoardStyle.values.byName(json['boardStyle'] as String),
        childGender: json['childGender'] == null
            ? null
            : ChildGender.values.byName(json['childGender'] as String),
        coreLevel: ((json['coreLevel'] as int?) ?? 1).clamp(1, 3),
        core: json['core'] == null
            ? CoreState.empty
            : CoreState.fromJson(json['core'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'version': version,
        'boardStyle': boardStyle.name,
        if (childGender != null) 'childGender': childGender!.name,
        'coreLevel': coreLevel,
        'core': core.toJson(),
        'speechRate': speechRate,
        'activeLanguage': activeLanguage,
        'categories': categories.map((c) => c.toJson()).toList(),
      };
}
