import 'board.dart';
import 'core_vocab.dart';

/// id -> display label for insights. Simple cards win, then core custom
/// words, then vocab words not already present. Falls back language -> en -> id.
Map<String, String> labelIndex(Board board, CoreVocab? vocab, String language) {
  final out = <String, String>{};
  for (final cat in board.categories) {
    for (final c in cat.cards) {
      out[c.id] = c.labels[language] ?? c.labels['en'] ?? c.id;
    }
  }
  for (final w in board.core.customWords) {
    out.putIfAbsent(w.id, () => w.labels[language] ?? w.labels['en'] ?? w.id);
  }
  for (final w in vocab?.words ?? const <CoreWord>[]) {
    out.putIfAbsent(w.id, () => w.label(language, board.childGender));
  }
  return out;
}
