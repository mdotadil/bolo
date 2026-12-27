import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/board.dart';
import '../../models/core_vocab.dart';
import '../../services/ai_support.dart';
import '../../services/settings_store.dart';
import '../board/board_providers.dart';
import 'core_vocab_provider.dart';
import 'fill_ai.dart';
import 'fill_rules.dart';
import 'sentence.dart';

/// Rule file text for a language. null: that language has no file.
final fillRulesSourceProvider =
    Provider<Future<String?> Function(String language)>(
      (_) => (language) async {
        try {
          return await rootBundle.loadString('assets/fill/$language.json');
        } catch (_) {
          return null;
        }
      },
    );

/// Missing or broken file gives FillRuleSet.empty. Never throws.
final fillRulesProvider = FutureProvider.family<FillRuleSet, String>((
  ref,
  language,
) async {
  try {
    final text = await ref.read(fillRulesSourceProvider)(language);
    if (text == null) return FillRuleSet.empty;
    return FillRuleSet.fromJson(jsonDecode(text) as Map<String, dynamic>);
  } catch (_) {
    return FillRuleSet.empty;
  }
});

String _label(SymbolCard card, String language) =>
    card.labels[language] ?? card.labels['en'] ?? '';

/// The tiles' labels joined by spaces: what Speak says today.
String plainSentence(List<SymbolCard> cards, String language) => [
  for (final c in cards) _label(c, language),
].where((w) => w.isNotEmpty).join(' ');

/// Label: the card's label in board.activeLanguage, as tapped (what the chip
/// shows). Type: the vocab word's, or for a photo word its folder's. Unknown
/// id: null type.
List<FillToken> fillTokens(
  List<SymbolCard> cards,
  CoreVocab vocab,
  Board board,
) {
  final folderOf = {for (final w in board.core.customWords) w.id: w.folderId};
  return [
    for (final c in cards)
      FillToken(
        id: c.id,
        label: _label(c, board.activeLanguage),
        type:
            vocab.word(c.id)?.type ?? vocab.folder(folderOf[c.id] ?? '')?.type,
      ),
  ];
}

/// What Speak will say. null: the setting is Off (no line, today's bar and
/// speech).
final fillLineProvider = Provider<String?>((ref) {
  var setting =
      ref.watch(settingsProvider).valueOrNull?.sentenceFill ??
      SentenceFill.rules;
  if (setting == SentenceFill.off) return null;
  // A restore can bring "ai" to a phone that cannot run it: it gets the rules.
  if (setting == SentenceFill.ai &&
      ref.watch(aiSupportedProvider).valueOrNull != true) {
    setting = SentenceFill.rules;
  }
  final cards = ref.watch(sentenceProvider);
  final board = ref.watch(boardNotifierProvider).valueOrNull;
  final language = board?.activeLanguage ?? 'en';
  if (setting == SentenceFill.ai) {
    final request = ref.watch(aiFillRequestProvider);
    final answer = ref.watch(aiFillProvider);
    return answer != null && answer.key == request?.key
        ? answer.text
        : plainSentence(cards, language);
  }
  final vocab = ref.watch(coreVocabProvider).valueOrNull;
  final rules = ref.watch(fillRulesProvider(language)).valueOrNull;
  if (board == null || vocab == null || rules == null) {
    return plainSentence(cards, language);
  }
  return fillWithRules(
    fillTokens(cards, vocab, board),
    rules,
    female: board.childGender == ChildGender.girl,
  );
});
