import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/board.dart';
import '../../models/core_vocab.dart';
import '../../models/grid_class.dart';
import '../board/board_providers.dart';
import '../core_board/core_vocab_provider.dart';
import 'add_card_sheet.dart';
import 'record_sheet.dart';

/// Every word of the board, to record, hide and add (and, on the Simple
/// board, reorder), with a search across all of them.
class WordsScreen extends ConsumerStatefulWidget {
  const WordsScreen({super.key});
  @override
  ConsumerState<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends ConsumerState<WordsScreen> {
  final _search = TextEditingController();
  int _categoryIndex = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim().toLowerCase();

  /// The typed text is in the word's name, in the board language or English.
  bool _matches(SymbolCard card, String lang) {
    final query = _query;
    return query.isEmpty ||
        [card.labels[lang], card.labels['en']].any(
            (label) => label != null && label.toLowerCase().contains(query));
  }

  @override
  Widget build(BuildContext context) {
    final boardAsync = ref.watch(boardNotifierProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Words')),
      body: boardAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load board: $e')),
        data: (board) => Column(children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 0),
            child: Semantics(
              identifier: 'word-search',
              child: TextField(
                key: const ValueKey('word-search'),
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search words',
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          key: const ValueKey('word-search-clear'),
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              // A phone held sideways has room for the keyboard or the list.
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              children: board.boardStyle == BoardStyle.core
                  ? _coreWords(board)
                  : _simpleWords(board),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _heading(String title) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 0),
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      );

  static const _noMatch = Padding(
    padding: EdgeInsetsDirectional.all(12),
    child: Text('No words match.'),
  );

  /// The picked category, to reorder. With a search: the matches of every
  /// category under its name, and no reorder.
  List<Widget> _simpleWords(Board board) {
    final lang = board.activeLanguage;
    String name(BoardCategory c) => c.names[lang] ?? c.names['en'] ?? '';
    if (_query.isNotEmpty) {
      final groups = [
        for (final c in board.categories)
          (name(c), c.cards.where((card) => _matches(card, lang)).toList()),
      ].where((group) => group.$2.isNotEmpty).toList();
      return [
        for (final (title, cards) in groups) ...[
          _heading(title),
          for (final card in cards) _cardRow(board, card),
        ],
        if (groups.isEmpty) _noMatch,
      ];
    }
    final category = board.categories[_categoryIndex];
    return [
      Padding(
        padding: const EdgeInsetsDirectional.all(12),
        child: Row(children: [
          Expanded(
            child: DropdownButton<int>(
              isExpanded: true,
              value: _categoryIndex,
              items: [
                for (var i = 0; i < board.categories.length; i++)
                  DropdownMenuItem(
                      value: i, child: Text(name(board.categories[i])))
              ],
              onChanged: (i) => setState(() => _categoryIndex = i ?? 0),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: () => showAddCardSheet(context, ref, category.id),
            icon: const Icon(Icons.add),
            label: const Text('Add card'),
          ),
        ]),
      ),
      ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        onReorderItem: (oldIndex, newIndex) => ref
            .read(boardNotifierProvider.notifier)
            .reorderCard(category.id, oldIndex, newIndex),
        children: [
          for (final card in category.cards) _cardRow(board, card),
        ],
      ),
    ];
  }

  /// The layout this device draws (phone if that class has none).
  GridLayout _deviceLayout(CoreVocab vocab) =>
      vocab.layouts[gridClassFor(MediaQuery.sizeOf(context))] ??
      vocab.layouts[GridClass.phone]!;

  /// Core words grouped by Home then each folder, with record and hide. With
  /// a search: only the matches, only the groups that have one, and no add.
  List<Widget> _coreWords(Board board) {
    final vocab = ref.watch(coreVocabProvider).valueOrNull;
    if (vocab == null) return const [];
    final lang = board.activeLanguage;
    final words = {for (final w in vocab.words) w.id: w};
    final layout = _deviceLayout(vocab);
    final pages = [
      ('home', 'Home'),
      for (final f in vocab.folders)
        if (layout.pages.containsKey(f.id))
          (f.id, f.labels[lang] ?? f.labels['en']!),
    ];
    final searching = _query.isNotEmpty;
    final groups = [
      for (final (id, title) in pages)
        (
          title,
          [
            for (final e in layout.pages[id] ?? const <LayoutEntry>[])
              if (words[e.ref] case final w?)
                w.toCard(
                  gender: board.childGender,
                  recordings: board.recordingsFor(w.id),
                ),
            for (final w
                in board.core.customWords.where((w) => w.folderId == id))
              SymbolCard(
                id: w.id,
                labels: w.labels,
                photoPath: w.photoPath,
                recordings: board.recordingsFor(w.id),
              ),
          ].where((card) => _matches(card, lang)).toList(),
        ),
    ];
    return [
      // Not while searching: beside the keyboard it would be the only row.
      if (!searching)
        Padding(
          padding: const EdgeInsetsDirectional.all(12),
          child: FilledButton.icon(
            key: const ValueKey('add-core-word'),
            onPressed: () => _addCoreWord(vocab),
            icon: const Icon(Icons.add),
            label: const Text('Add photo word'),
          ),
        ),
      for (final (title, cards) in groups)
        if (!searching || cards.isNotEmpty) ...[
          _heading(title),
          for (final card in cards) _coreRow(board, card),
        ],
      if (searching && groups.every((group) => group.$2.isEmpty)) _noMatch,
    ];
  }

  Widget _coreRow(Board board, SymbolCard card) => ListTile(
    key: ValueKey('row-${card.id}'),
    leading: SizedBox(width: 40, height: 40, child: _thumb(card)),
    title: Text(card.labels[board.activeLanguage] ?? card.labels['en'] ?? ''),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: ValueKey('mic-${card.id}'),
          icon: const Icon(Icons.mic_none),
          onPressed: () => showRecordSheet(context, ref, card),
        ),
        Switch(
          key: ValueKey('switch-${card.id}'),
          value: !board.core.hiddenIds.contains(card.id),
          onChanged: (_) => ref
              .read(boardNotifierProvider.notifier)
              .toggleCoreHidden(card.id),
        ),
      ],
    ),
  );

  Future<void> _addCoreWord(CoreVocab vocab) async {
    final messenger = ScaffoldMessenger.of(context);
    final layout = _deviceLayout(vocab);
    final lang = ref.read(boardNotifierProvider).value?.activeLanguage ?? 'en';
    final folder = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Which folder?'),
        children: [
          for (final f in vocab.folders)
            if (layout.pages.containsKey(f.id))
              SimpleDialogOption(
              key: ValueKey('pick-folder-${f.id}'),
              onPressed: () => Navigator.of(c).pop(f.id),
              child: Text(f.labels[lang] ?? f.labels['en']!),
            ),
        ],
      ),
    );
    if (folder == null || !mounted) return;
    // The grid class this device draws the board with.
    final grid = gridClassFor(MediaQuery.sizeOf(context));
    showAddCardSheet(
      context,
      ref,
      folder,
      onSave: (label, path) async {
        final ok = await ref
            .read(boardNotifierProvider.notifier)
            .addCoreCustomWord(
              folderId: folder,
              label: label,
              photoPath: path,
              grid: grid,
              vocab: vocab,
            );
        if (!ok) {
          try {
            File(path).deleteSync(); // nothing saved: do not orphan the photo
          } catch (_) {}
          messenger.showSnackBar(
            const SnackBar(content: Text('This folder is full.')),
          );
        }
        return ok;
      },
    );
  }

  Widget _cardRow(Board board, SymbolCard card) {
    return ListTile(
      key: ValueKey('row-${card.id}'),
      leading: SizedBox(width: 40, height: 40, child: _thumb(card)),
      title: Text(card.labels[board.activeLanguage] ?? card.labels['en'] ?? ''),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          key: ValueKey('mic-${card.id}'),
          icon: const Icon(Icons.mic_none),
          onPressed: () => showRecordSheet(context, ref, card),
        ),
        Semantics(
          identifier: 'switch-${card.id}',
          child: Switch(
            key: ValueKey('switch-${card.id}'),
            value: !card.hidden,
            onChanged: (_) =>
                ref.read(boardNotifierProvider.notifier).toggleHidden(card.id),
          ),
        ),
      ]),
    );
  }

  Widget _thumb(SymbolCard card) {
    if (card.photoPath != null) {
      return Image.file(File(card.photoPath!),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink());
    }
    if (card.symbolAsset != null) return SvgPicture.asset(card.symbolAsset!);
    return const SizedBox.shrink();
  }
}
