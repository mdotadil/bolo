import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/board.dart';
import '../../models/core_vocab.dart';
import '../../models/grid_class.dart';
import '../core_board/core_vocab_provider.dart';
import '../../services/app_channel.dart';
import '../../services/backup_service.dart';
import '../../services/settings_store.dart';
import '../../services/telemetry_service.dart';
import '../board/board_providers.dart';
import 'about_page.dart';
import 'add_card_sheet.dart';
import 'insights_section.dart';
import 'record_sheet.dart';
import 'supporter_section.dart';
import 'type_to_speak.dart';

class ParentScreen extends ConsumerStatefulWidget {
  const ParentScreen({super.key});
  @override
  ConsumerState<ParentScreen> createState() => _ParentScreenState();
}

class _ParentScreenState extends ConsumerState<ParentScreen> {
  int _categoryIndex = 0;
  double? _pendingRate;

  @override
  Widget build(BuildContext context) {
    final boardAsync = ref.watch(boardNotifierProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Parent mode')),
      body: boardAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load board: $e')),
        data: (board) {
          final category = board.categories[_categoryIndex];
          final core = board.boardStyle == BoardStyle.core;
          return ListView(children: [
            _boardSection(board),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 0),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Row(children: [
                  const Text('Board language'),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    key: const ValueKey('language-switch'),
                    value: board.activeLanguage,
                    items: [
                      for (final lang in supportedLanguages)
                        DropdownMenuItem(
                            value: lang,
                            child: Text(languageDisplayNames[lang]!)),
                    ],
                    onChanged: (lang) {
                      if (lang == null) return;
                      ref
                          .read(boardNotifierProvider.notifier)
                          .setActiveLanguage(lang);
                      ref.read(telemetryProvider).log(
                          ParentEvent.languageChanged,
                          params: {'language': lang});
                    },
                  ),
                ]),
                FutureBuilder<bool>(
                  future: ref
                      .read(speechServiceProvider)
                      .languageAvailable(board.activeLanguage),
                  builder: (context, snap) => snap.data == false
                      ? Padding(
                          padding: const EdgeInsetsDirectional.only(top: 4),
                          child: Text(
                            '${languageDisplayNames[board.activeLanguage]} voice not available on this phone — recordings will be used.',
                            key: const ValueKey('voice-unavailable-note'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ]),
            ),
            if (!core) ...[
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
                              value: i,
                              child: Text(board.categories[i].names[board.activeLanguage] ??
                                  board.categories[i].names['en'] ??
                                  ''))
                      ],
                      onChanged: (i) => setState(() => _categoryIndex = i ?? 0),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: () =>
                        showAddCardSheet(context, ref, category.id),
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
                  for (final card in category.cards)
                    _cardRow(board, card),
                ],
              ),
              ],
            if (core) ..._coreWords(board),
            Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Row(children: [
                const Text('Speech speed'),
                Expanded(
                  child: Slider(
                    key: const ValueKey('rate-slider'),
                    value: _pendingRate ?? board.speechRate,
                    min: 0.3,
                    max: 0.7,
                    onChanged: (v) => setState(() => _pendingRate = v),
                    onChangeEnd: (v) async {
                      await ref
                          .read(boardNotifierProvider.notifier)
                          .setSpeechRate(v);
                      if (!mounted) return;
                      setState(() => _pendingRate = null);
                    },
                  ),
                ),
              ]),
            ),
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: 12),
              child: TypeToSpeak(),
            ),
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: 12),
              child: InsightsSection(),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('backup-button'),
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Backup'),
                    onPressed: () async {
                      final docs = ref.read(docsDirProvider);
                      await ref.read(usageStoreProvider).flush();
                      final file =
                          await BackupService(docs).createBackup();
                      await SharePlus.instance.share(
                          ShareParams(files: [XFile(file.path)]));
                      ref.read(telemetryProvider).log(ParentEvent.backupCreated);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('restore-button'),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Restore'),
                    onPressed: () => _restoreFlow(context),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('about-privacy'),
                  icon: const Icon(Icons.privacy_tip_outlined),
                  label: const Text('About and privacy'),
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AboutPage())),
                ),
              ),
            ),
            if (appChannel == AppChannel.store)
              Padding(
                padding:
                    const EdgeInsetsDirectional.symmetric(horizontal: 12),
                child: SwitchListTile(
                  key: const ValueKey('diagnostics-toggle'),
                  contentPadding: EdgeInsetsDirectional.zero,
                  title: const Text('Share anonymous diagnostics'),
                  subtitle: const Text(
                      'Crash reports and parent-mode feature counts. Never her words, recordings, or photos.'),
                  value:
                      ref.watch(settingsProvider).value?.telemetryEnabled ??
                          true,
                  onChanged: (v) async {
                    await ref
                        .read(settingsProvider.notifier)
                        .setTelemetryEnabled(v);
                    // Safe: this branch only renders in the store channel,
                    // where main() has initialized Firebase.
                    await FirebaseCrashlytics.instance
                        .setCrashlyticsCollectionEnabled(v);
                    await FirebaseAnalytics.instance
                        .setAnalyticsCollectionEnabled(v);
                  },
                ),
              ),
            if (appChannel == AppChannel.store)
              const Padding(
                padding:
                    EdgeInsetsDirectional.symmetric(horizontal: 12),
                child: SupporterSection(),
              ),
          ]);
        },
      ),
    );
  }

  Widget _boardSection(Board board) {
    final notifier = ref.read(boardNotifierProvider.notifier);
    final core = board.boardStyle == BoardStyle.core;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Board'),
          const SizedBox(height: 8),
          SegmentedButton<BoardStyle>(
            key: const ValueKey('board-style'),
            segments: const [
              ButtonSegment(value: BoardStyle.simple, label: Text('Simple')),
              ButtonSegment(value: BoardStyle.core, label: Text('Core words')),
            ],
            selected: {board.boardStyle},
            onSelectionChanged: (s) async {
              final style = s.first;
              if (style == BoardStyle.core && board.childGender == null) {
                final g = await _askGender();
                if (g == null) return;
                await notifier.setChildGender(g);
              }
              await notifier.setBoardStyle(style);
            },
          ),
          if (core) ...[
            const SizedBox(height: 12),
            const Text('Level'),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              key: const ValueKey('level-segments'),
              segments: const [
                ButtonSegment(value: 1, label: Text('1')),
                ButtonSegment(value: 2, label: Text('2')),
                ButtonSegment(value: 3, label: Text('3')),
              ],
              selected: {board.coreLevel},
              onSelectionChanged: (s) => notifier.setCoreLevel(s.first),
            ),
            const Padding(
              padding: EdgeInsetsDirectional.only(top: 4),
              child: Text(
                'More words appear as your child learns. Words never move.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Child'),
            const SizedBox(height: 8),
            SegmentedButton<ChildGender>(
              key: const ValueKey('gender-segments'),
              emptySelectionAllowed: true,
              segments: const [
                ButtonSegment(value: ChildGender.boy, label: Text('Boy')),
                ButtonSegment(value: ChildGender.girl, label: Text('Girl')),
              ],
              selected: {if (board.childGender != null) board.childGender!},
              onSelectionChanged: (s) {
                if (s.isNotEmpty) notifier.setChildGender(s.first);
              },
            ),
            const SizedBox(height: 12),
            const Text('Whole sentences'),
            const SizedBox(height: 8),
            SegmentedButton<SentenceFill>(
              key: const ValueKey('fill-segments'),
              segments: const [
                ButtonSegment(value: SentenceFill.off, label: Text('Off')),
                ButtonSegment(value: SentenceFill.rules, label: Text('Rules')),
              ],
              selected: {
                ref.watch(settingsProvider).value?.sentenceFill ??
                    SentenceFill.rules,
              },
              onSelectionChanged: (s) => ref
                  .read(settingsProvider.notifier)
                  .setSentenceFill(s.first),
            ),
            const Padding(
              padding: EdgeInsetsDirectional.only(top: 4),
              child: Text(
                'Adds small words like "to" and "the" when a sentence is spoken.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<ChildGender?> _askGender() => showDialog<ChildGender>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Is your child a boy or a girl?'),
      content: const Text(
        'Bolo uses this for word forms in Urdu, Arabic, French and Spanish.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(c).pop(ChildGender.boy),
          child: const Text('Boy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(c).pop(ChildGender.girl),
          child: const Text('Girl'),
        ),
      ],
    ),
  );

  /// The layout this device draws (phone if that class has none).
  GridLayout _deviceLayout(CoreVocab vocab) =>
      vocab.layouts[gridClassFor(MediaQuery.sizeOf(context))] ??
      vocab.layouts[GridClass.phone]!;

  /// Core words grouped by Home then each folder, with record and hide.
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
    return [
      Padding(
        padding: const EdgeInsetsDirectional.all(12),
        child: FilledButton.icon(
          key: const ValueKey('add-core-word'),
          onPressed: () => _addCoreWord(vocab),
          icon: const Icon(Icons.add),
          label: const Text('Add photo word'),
        ),
      ),
      for (final (id, title) in pages) ...[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 0),
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        for (final e in layout.pages[id] ?? const <LayoutEntry>[])
          if (words[e.ref] case final w?)
            _coreRow(
              board,
              w.toCard(
                gender: board.childGender,
                recordings: board.recordingsFor(w.id),
              ),
            ),
        for (final w in board.core.customWords.where((w) => w.folderId == id))
          _coreRow(
            board,
            SymbolCard(
              id: w.id,
              labels: w.labels,
              photoPath: w.photoPath,
              recordings: board.recordingsFor(w.id),
            ),
          ),
      ],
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

  Future<void> _restoreFlow(BuildContext context) async {
    const typeGroup = XTypeGroup(label: 'Bolo backup', extensions: ['bolo']);
    final picked = await openFile(acceptedTypeGroups: [typeGroup]);
    if (picked == null || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('restore-confirm'),
        title: const Text('Restore backup?'),
        content: Text(
            'This replaces the current board, photos, and recordings with the backup "${picked.name}". This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Restore')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await BackupService(ref.read(docsDirProvider))
          .restore(File(picked.path));
      ref.read(telemetryProvider).log(ParentEvent.backupRestored);
    } on FormatException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Restore failed — your board may be incomplete. '
              'Try again or restore another backup.')));
    } finally {
      // Reload from disk on every post-confirmation attempt — success,
      // FormatException, or anything else — so the UI never keeps showing
      // stale in-memory state after a restore that touched disk.
      ref.invalidate(boardNotifierProvider);
    }
  }
}
