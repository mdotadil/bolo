import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/board.dart';

const maxSentenceWords = 20;

class SentenceNotifier extends Notifier<List<SymbolCard>> {
  @override
  List<SymbolCard> build() => const [];

  void add(SymbolCard card) {
    if (state.length >= maxSentenceWords) return;
    state = [...state, card];
  }

  void deleteLast() {
    if (state.isEmpty) return;
    state = state.sublist(0, state.length - 1);
  }

  void clear() => state = const [];
}

final sentenceProvider =
    NotifierProvider<SentenceNotifier, List<SymbolCard>>(SentenceNotifier.new);
