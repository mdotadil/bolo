import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/board.dart';
import '../../models/core_vocab.dart';
import '../../models/grid_class.dart';
import '../../theme.dart';
import '../board/board_providers.dart';
import '../board/card_tile.dart';
import '../board/empty_slot.dart';
import '../parent/hold_to_open.dart';
import '../parent/parent_screen.dart';
import 'core_vocab_provider.dart';
import 'sentence.dart';
import 'sentence_bar.dart';

final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

const _home = 'home';

/// Taps this soon after a page change are the finger that changed the page.
const _ghostTap = Duration(milliseconds: 300);

class CoreBoardScreen extends ConsumerStatefulWidget {
  const CoreBoardScreen({super.key});

  @override
  ConsumerState<CoreBoardScreen> createState() => _CoreBoardScreenState();
}

class _CoreBoardScreenState extends ConsumerState<CoreBoardScreen> {
  GridClass? _grid;
  String _page = _home;
  DateTime? _ignoreUntil;

  bool get _compact => _grid == GridClass.phone;

  bool get _ignoring {
    final until = _ignoreUntil;
    final now = ref.read(clockProvider)();
    // A clock that jumps backwards must never freeze the board.
    return until != null &&
        now.isBefore(until) &&
        until.difference(now) <= _ghostTap;
  }

  void _open(String page) {
    if (_ignoring) return;
    _go(page);
  }

  void _go(String page) => setState(() {
    _page = page;
    _ignoreUntil = ref.read(clockProvider)().add(_ghostTap);
  });

  void _say(SymbolCard card, Board board) {
    if (_ignoring) return;
    ref
        .read(boardNotifierProvider.notifier)
        .speakAndCount(card, female: board.childGender == ChildGender.girl);
    ref.read(sentenceProvider.notifier).add(card);
    if (_page != _home) _go(_home);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Before the first real frame the size can be empty: wait for it.
    if (_grid == null && size.isEmpty) return const SizedBox.shrink();
    // Fixed once: rotation, split screen or resizing never reflow the grid.
    final grid = _grid ??= gridClassFor(size);
    final board = ref.watch(boardNotifierProvider).valueOrNull;
    final vocab = ref.watch(coreVocabProvider).valueOrNull;
    final sentence = ref.watch(sentenceProvider);
    // Child-facing screen: loading/error states are calm empty screens.
    if (board == null || vocab == null) {
      return const Scaffold(body: SizedBox.expand());
    }
    final lang = board.activeLanguage;
    final female = board.childGender == ChildGender.girl;
    final rtl = lang == 'ur' || lang == 'ar';
    final layout = vocab.layouts[grid]!;

    return Scaffold(
      body: SafeArea(
        child: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: Column(
            children: [
              SentenceBar(
                words: sentence,
                language: lang,
                onSpeak: () => ref
                    .read(speechServiceProvider)
                    .speakSentence(sentence, language: lang, female: female),
                onDeleteLast: () =>
                    ref.read(sentenceProvider.notifier).deleteLast(),
                onClear: () => ref.read(sentenceProvider.notifier).clear(),
                trailing: _gate(context),
                height: _compact ? 64 : 84,
              ),
              Expanded(
                child: _gridView(layout, _cells(vocab, layout, grid, board)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<(int, int), Widget> _cells(
    CoreVocab vocab,
    GridLayout layout,
    GridClass grid,
    Board board,
  ) {
    final words = {for (final w in vocab.words) w.id: w};
    final folders = {for (final f in vocab.folders) f.id: f};
    final lang = board.activeLanguage;
    final cells = <(int, int), Widget>{};

    for (final e in layout.pages[_page] ?? const <LayoutEntry>[]) {
      cells[(e.row, e.col)] = _entry(e.ref, words, folders, board);
    }

    final custom = board.core.customWords
        .where((w) => w.folderId == _page)
        .toList();
    final taken = <(int, int)>{};
    final placed = <(CoreCustomWord, (int, int))>[];
    final slotless = <CoreCustomWord>[];
    for (final w in custom) {
      final s = w.slots[grid];
      // A stored slot that is off the grid, on a layout entry or already
      // used counts as no slot: the word moves, it never disappears.
      if (s != null &&
          s.$1 >= 0 &&
          s.$1 < layout.rows &&
          s.$2 >= 0 &&
          s.$2 < layout.cols &&
          !cells.containsKey(s) && // a layout entry
          taken.add(s)) {
        placed.add((w, s));
      } else {
        slotless.add(w);
      }
    }
    for (final w in slotless) {
      // Not persisted: the order of creation decides, so it is stable.
      final s = firstFreeSlot(layout, _page, taken);
      if (s == null) break; // page full
      taken.add(s);
      placed.add((w, s));
    }
    for (final (w, slot) in placed) {
      if (board.core.hiddenIds.contains(w.id)) continue;
      final card = SymbolCard(
        id: w.id,
        labels: w.labels,
        photoPath: w.photoPath,
        recordings: board.recordingsFor(w.id),
      );
      cells[slot] = CardTile(
        key: ValueKey(w.id),
        card: card,
        language: lang,
        fill: BoloTheme.wordType[folders[_page]?.type],
        compact: _compact,
        onTap: () => _say(card, board),
      );
    }
    return cells;
  }

  Widget _entry(
    String id,
    Map<String, CoreWord> words,
    Map<String, CoreFolder> folders,
    Board board,
  ) {
    if (id == _home) return _HomeTile(onTap: () => _open(_home));
    if (id.startsWith('folder:')) {
      final f = folders[id.substring('folder:'.length)];
      if (f == null || f.level > board.coreLevel) return const EmptySlot();
      return CardTile(
        key: ValueKey(id),
        card: SymbolCard(id: id, labels: f.labels, symbolAsset: f.symbolAsset),
        language: board.activeLanguage,
        fill: BoloTheme.wordType[f.type],
        compact: _compact,
        onTap: () => _open(f.id),
      );
    }
    final w = words[id];
    if (w == null ||
        w.level > board.coreLevel ||
        board.core.hiddenIds.contains(w.id)) {
      return const EmptySlot();
    }
    final card = w.toCard(
      gender: board.childGender,
      recordings: board.recordingsFor(w.id),
    );
    return CardTile(
      // A key per word: a new page never animates the old tile's colour.
      key: ValueKey(id),
      card: card,
      language: board.activeLanguage,
      fill: BoloTheme.wordType[w.type],
      compact: _compact,
      onTap: () => _say(card, board),
    );
  }

  /// Fixed rows x cols, no scrolling: every spot keeps its size and place.
  Widget _gridView(GridLayout layout, Map<(int, int), Widget> cells) => Padding(
    padding: const EdgeInsetsDirectional.all(3),
    child: Column(
      children: [
        for (var r = 0; r < layout.rows; r++)
          Expanded(
            child: Row(
              children: [
                for (var c = 0; c < layout.cols; c++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.all(3),
                      child: cells[(r, c)] ?? const EmptySlot(),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );

  // Same gate as BoardScreen.gateSlot.
  Widget _gate(BuildContext context) => HoldToOpen(
    onOpen: () => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ParentScreen())),
    child: const Padding(
      padding: EdgeInsetsDirectional.all(12),
      child: Icon(
        Icons.settings_outlined,
        size: 24,
        color: BoloTheme.cardBorder,
      ),
    ),
  );
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Home',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: BoloTheme.card,
          border: Border.all(color: BoloTheme.cardBorder, width: 2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Icon(Icons.home_outlined, size: 36, color: BoloTheme.text),
        ),
      ),
    ),
  );
}
