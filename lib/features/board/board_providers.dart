import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/board.dart';
import '../../models/core_vocab.dart';
import '../../models/grid_class.dart';
import '../../services/board_store.dart';
import '../../services/recording_player.dart';
import '../../services/speech_service.dart';
import '../../services/usage_store.dart';

final boardStoreProvider =
    Provider<BoardStore>((ref) => throw UnimplementedError('override in main'));

final ttsProvider =
    Provider<Tts>((ref) => throw UnimplementedError('override in main'));

final docsDirProvider =
    Provider<Directory>((ref) => throw UnimplementedError('override in main'));

final speechServiceProvider = Provider<SpeechService>((ref) => SpeechService(
    ref.watch(ttsProvider), ref.watch(recordingPlayerProvider),
    docsDir: ref.watch(docsDirProvider)));

final usageStoreProvider =
    Provider<UsageStore>((ref) => UsageStore(ref.watch(docsDirProvider)));

final selectedCategoryProvider = StateProvider<int>((ref) => 0);

final boardNotifierProvider =
    AsyncNotifierProvider<BoardNotifier, Board>(BoardNotifier.new);

class BoardNotifier extends AsyncNotifier<Board> {
  @override
  Future<Board> build() async {
    final board = await ref.read(boardStoreProvider).load();
    try {
      await _configureSpeech(board);
    } catch (_) {
      // TTS platform channel can throw (no engine, missing voice). Speech
      // becomes silently unavailable rather than blanking the whole app.
    }
    return board;
  }

  Future<void> _configureSpeech(Board b) =>
      ref.read(speechServiceProvider).configure(
          rate: b.speechRate,
          language: b.activeLanguage,
          gender: b.childGender);

  Future<void> _update(Board next) async {
    state = AsyncData(next);
    await ref.read(boardStoreProvider).save(next);
  }

  Board get _board => state.value!;

  /// Applies [change] to the card with [cardId], wherever its category is.
  Future<void> _mapCard(String cardId, SymbolCard Function(SymbolCard) change) {
    return _update(_board.copyWith(categories: [
      for (final cat in _board.categories)
        cat.copyWith(cards: [
          for (final c in cat.cards) c.id == cardId ? change(c) : c
        ])
    ]));
  }

  Future<void> toggleHidden(String cardId) =>
      _mapCard(cardId, (c) => c.copyWith(hidden: !c.hidden));

  bool _isSimpleCard(String id) =>
      _board.categories.any((cat) => cat.cards.any((c) => c.id == id));

  /// Shared ids live on the Simple card (both boards hear it); core-only
  /// words and photo words keep theirs in `core.recordings`.
  Future<void> _mapRecordings(
    String id,
    Map<String, String> Function(Map<String, String>) change,
  ) {
    if (_isSimpleCard(id)) {
      return _mapCard(id, (c) => c.copyWith(recordings: change(c.recordings)));
    }
    final all = {..._board.core.recordings};
    final next = change(all[id] ?? const {});
    if (next.isEmpty) {
      all.remove(id);
    } else {
      all[id] = next;
    }
    return _update(_board.copyWith(core: _board.core.copyWith(recordings: all)));
  }

  Future<void> setRecording(String cardId, String lang, String relativePath) =>
      _mapRecordings(cardId, (r) => {...r, lang: relativePath});

  Future<void> removeRecording(String cardId, String lang) =>
      _mapRecordings(cardId, (r) => {...r}..remove(lang));

  Future<void> toggleCoreHidden(String id) {
    final hidden = {..._board.core.hiddenIds};
    if (!hidden.remove(id)) hidden.add(id);
    return _update(
        _board.copyWith(core: _board.core.copyWith(hiddenIds: hidden)));
  }

  /// False (nothing saved) when the folder has no free cell on [grid].
  Future<bool> addCoreCustomWord({
    required String folderId,
    required String label,
    required String photoPath,
    required GridClass grid,
    required CoreVocab vocab,
  }) async {
    final layout = vocab.layouts[grid]!;
    final existing = _board.core.customWords;
    final taken = {
      for (final (_, s) in placeCustomWords(layout, folderId, grid, existing))
        s
    };
    final slot = firstFreeSlot(layout, folderId, taken);
    if (slot == null) return false;
    final word = CoreCustomWord(
      id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
      folderId: folderId,
      labels: {'en': label},
      photoPath: photoPath,
      slots: {grid: slot},
    );
    await _update(_board.copyWith(
        core: _board.core.copyWith(customWords: [...existing, word])));
    return true;
  }

  Future<void> setCustomLabels(String cardId, {String? en, String? ur}) =>
      _mapCard(cardId, (c) {
        final labels = Map<String, String>.from(c.labels);
        if (en != null && en.trim().isNotEmpty) labels['en'] = en.trim();
        if (ur != null && ur.trim().isNotEmpty) labels['ur'] = ur.trim();
        return c.copyWith(labels: labels);
      });

  Future<void> reorderCard(String categoryId, int oldIndex, int newIndex) {
    return _update(_board.copyWith(categories: [
      for (final cat in _board.categories)
        if (cat.id != categoryId)
          cat
        else
          cat.copyWith(cards: _moved(cat.cards, oldIndex, newIndex))
    ]));
  }

  List<SymbolCard> _moved(List<SymbolCard> cards, int oldIndex, int newIndex) {
    final list = [...cards];
    // onReorderItem already adjusts newIndex for the removed item, no decrement needed
    list.insert(newIndex, list.removeAt(oldIndex));
    return list;
  }

  Future<void> addCustomCard(
      {required String categoryId,
      required String label,
      required String photoPath}) {
    final card = SymbolCard(
      id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
      labels: {'en': label},
      photoPath: photoPath,
    );
    return _update(_board.copyWith(categories: [
      for (final cat in _board.categories)
        if (cat.id != categoryId)
          cat
        else
          cat.copyWith(cards: [...cat.cards, card])
    ]));
  }

  Future<void> setSpeechRate(double rate) async {
    await _update(_board.copyWith(speechRate: rate));
    await _configureSpeech(_board);
  }

  Future<void> setBoardStyle(BoardStyle style) =>
      _update(_board.copyWith(boardStyle: style));

  Future<void> setChildGender(ChildGender gender) async {
    await _update(_board.copyWith(childGender: gender));
    try {
      await _configureSpeech(_board); // the voice follows boy or girl
    } catch (_) {
      // Speech config failure never blocks the board (same rule as build()).
    }
  }

  Future<void> setCoreLevel(int level) =>
      _update(_board.copyWith(coreLevel: level.clamp(1, 3)));

  Future<void> setActiveLanguage(String lang) async {
    await _update(_board.copyWith(activeLanguage: lang));
    try {
      await _configureSpeech(_board);
    } catch (_) {
      // Speech config failure never blocks the board (same rule as build()).
    }
  }

  Future<void> speakAndCount(SymbolCard card, {bool female = false}) async {
    await ref
        .read(speechServiceProvider)
        .speakCard(card, language: _board.activeLanguage, female: female);
    ref.read(usageStoreProvider).recordTap(card.id); // fire-and-forget buffer
  }
}
