# Bolo Core-Word Board Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a second, landscape "Core words" board for nonverbal kids aged 6-12 (fixed-position core words, colour by word type, topic folders, sentence bar, 3 growth levels, 5 languages with gender forms) next to today's untouched Simple board.

**Architecture:** The vocabulary and its fixed positions live in a bundled JSON asset (`assets/board/core_board.json`) parsed into `CoreVocab`. Per-family state (board style, child gender, level, hidden core words, custom folder photo words, core-only recordings) is added to the existing `Board` model as schema v4. A new `lib/features/core_board/` feature renders a fixed rows×cols grid per device class and reuses `CardTile`, `SpeechService`, `BoardNotifier` and the grown-up gate.

**Tech Stack:** Flutter (Dart ^3.12), flutter_riverpod 2.6, flutter_tts, audioplayers, flutter_svg. No new packages.

**Spec:** `docs/superpowers/specs/2026-11-13-bolo-core-board-design.md` (read it before any task).

**Workspace:** `/Users/adil/brain/Personal/Bolo/.claude/worktrees/merge-v3`, branch `feature/core-board`. Never switch branches in `/Users/adil/brain/Personal/Bolo` (shared checkout).

## Global Constraints

- No new pubspec dependencies (closed list).
- Tests: always `flutter test --concurrency=1` (the sandbox silently drops suites otherwise). Real `dart:io` writes inside `testWidgets` must run in `tester.runAsync` with bounded `pump()`s; never `pumpAndSettle` inside `runAsync`.
- `flutter analyze` must stay at "No issues found!".
- Sensory rules: no animations beyond the existing 150 ms tap highlight; no sounds except speech; nothing on the board moves on its own.
- Colours are defined only in `lib/theme.dart`.
- Use `EdgeInsetsDirectional` / `AlignmentDirectional` (RTL-safe, existing convention).
- Languages are exactly `supportedLanguages` (`en, ur, ar, fr, es`) from `lib/models/board.dart`.
- Child-facing code (`lib/features/board/`, `lib/features/core_board/`) never imports telemetry, firebase or analytics.
- SVGs never contain `<style>` or `class=`; run `tool/inline_svg_styles.py` on every imported Mulberry SVG.
- Symbols: Mulberry Symbols only (CC-BY-SA). Never copy a commercial AAC layout (LAMP WFL, TD Snap Core First, Proloquo2Go Crescendo) or non-commercial art (ARASAAC, LessonPix).
- Grid sizes: tablet 10 cols × 6 rows, phone 8 cols × 4 rows; tablet when `shortestSide >= 600`.
- Folder "home" button sits at row 0, col 0 of every folder page (mirrored by RTL automatically).
- Ghost-tap window: 300 ms after any page change. Sentence word gap (no-voice fallback): 300 ms.
- Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Upgrading families:** a v3 `board.json` with hidden cards, recordings and custom photo cards loads as v4 with identical Simple-board data (only change: hidden cards leave blank slots). Pinned in Task 1 and Task 6.
2. **Backup from a tablet restored on a phone:** custom core photo words with only a `tablet` slot get a free phone slot that never overlaps a vocabulary entry. Pinned in Task 12.
3. **Language switch with a sentence already built:** sentence chips re-label in the new language and the bar flips to RTL for ur/ar. Pinned in Task 8.
4. **Missing label for the active language** (custom photo word has only `en`): tile and speech fall back to English, no crash, no blank tile. Pinned in Task 9.
5. **No TTS engine at all** (`languageAvailable` throws): speak-all falls back to word-by-word, never throws. Pinned in Task 7.

---

### Task 1: Board model v4 + migration

**Files:**
- Create: `lib/models/grid_class.dart`
- Modify: `lib/models/board.dart`, `lib/services/board_store.dart` (only if the v3→v4 path needs it; `_migrate` already runs for older files)
- Test: `test/models/board_test.dart`, `test/services/board_store_test.dart`

**Interfaces:**
- Produces:
  - `enum GridClass { phone, tablet }` and `GridClass gridClassFor(Size size)` (`size.shortestSide >= 600` → tablet) in `grid_class.dart`.
  - `enum BoardStyle { simple, core }`, `enum ChildGender { boy, girl }` (JSON: enum `.name`).
  - `class CoreCustomWord { String id; String folderId; Map<String,String> labels; String photoPath; Map<GridClass,(int,int)> slots; }` with `fromJson`/`toJson` (slots JSON: `{"phone":[r,c]}`) and `copyWith({String? photoPath, Map<GridClass,(int,int)>? slots})`.
  - `class CoreState { Set<String> hiddenIds; List<CoreCustomWord> customWords; Map<String, Map<String,String>> recordings; static const empty; }` with JSON + `copyWith`.
  - `Board` gains `BoardStyle boardStyle` (default simple), `ChildGender? childGender` (null = never asked), `int coreLevel` (default 1, clamped 1..3 in `fromJson`), `CoreState core` (default empty). `Board.currentVersion = 4`. `copyWith` accepts all four (use a sentinel or `ChildGender? Function()?` so gender can be set; it is never reset to null).
  - `Map<String,String> Board.recordingsFor(String id)`: the Simple-board card with that id's recordings if one exists, else `core.recordings[id] ?? {}`.

- [ ] **Step 1: Write failing tests** in `test/models/board_test.dart`:
  - `v4 round trip keeps core fields`: build a Board with `boardStyle: core`, `childGender: girl`, `coreLevel: 2`, `core` with hiddenIds `{'go'}`, one custom word (`slots: {GridClass.phone: (1, 2)}`), recordings `{'go': {'en': 'recordings/go-en.m4a'}}`; `Board.fromJson(jsonDecode(jsonEncode(b.toJson())))` equals field by field.
  - `v3 json defaults`: a v3 map without new keys → `boardStyle == simple`, `childGender == null`, `coreLevel == 1`, `core.hiddenIds.isEmpty`, `version == 4`.
  - `coreLevel clamps`: 0 → 1, 9 → 3.
  - `recordingsFor prefers the simple card`: card `eat` has `{'en':'a'}` and core.recordings has `{'eat': {'en':'b'}}` → `{'en':'a'}`; id only in core → core map; unknown id → `{}`.
  - `gridClassFor`: `Size(800,360)` → phone, `Size(1280,800)` → tablet, `Size(600,1000)` → tablet.
- [ ] **Step 2: Write failing test** in `test/services/board_store_test.dart`: `v3 file upgrades to v4 unchanged`: write a v3 `board.json` (from the default board, with card `drink` hidden, a recording on `eat`, and one custom photo card), `load()` → same category/card order, `drink.hidden`, recording kept, custom card kept, `boardStyle == simple`; file on disk now has `"version": 4`. (Use `tester`-free `test` with a temp dir, as the existing store tests do.)
- [ ] **Step 3: Run** `flutter test --concurrency=1 test/models/board_test.dart test/services/board_store_test.dart` → FAIL.
- [ ] **Step 4: Implement** the model changes. `_migrate` already preserves order/hidden/custom cards and merges labels; confirm it needs no change for v3 input.
- [ ] **Step 5: Run** the two files, then the full suite → PASS (127 + new).
- [ ] **Step 6: Commit** `feat: board schema v4 (board style, child gender, core level, core state)`.

### Task 2: CoreVocab model + provider

**Files:**
- Create: `lib/models/core_vocab.dart`, `lib/features/core_board/core_vocab_provider.dart`
- Test: `test/models/core_vocab_test.dart`

**Interfaces:**
- Consumes: `GridClass`, `ChildGender`, `SymbolCard` (Task 1).
- Produces:
  - `enum WordType { people, action, describe, thing, social, question, little }` (JSON `.name`).
  - `class CoreWord { String id; WordType type; int level; Map<String,Object> labels; String? symbolAsset; String label(String language, ChildGender? gender); SymbolCard toCard({ChildGender? gender, Map<String,String> recordings = const {}}); }`. A label value is a `String` or `{"m": String, "f": String}`. `label`: missing language → `en`; gendered → `f` for girl, else `m`. `toCard` resolves every language.
  - `class CoreFolder { String id; WordType type; int level; Map<String,String> labels; String? symbolAsset; }`.
  - `class LayoutEntry { String ref; int row; int col; }`. `ref` is a word id, `folder:<folderId>`, or `home`.
  - `class GridLayout { int cols; int rows; Map<String, List<LayoutEntry>> pages; }` (page ids: `home` and folder ids).
  - `class CoreVocab { List<CoreWord> words; List<CoreFolder> folders; Map<GridClass, GridLayout> layouts; CoreWord? word(String id); CoreFolder? folder(String id); factory CoreVocab.fromJson(Map<String,dynamic>); }`.
  - `(int,int)? firstFreeSlot(GridLayout layout, String pageId, Set<(int,int)> taken)`: row-major from (0,0), skipping cells used by that page's entries and `taken`; null when full.
  - Providers: `coreVocabSourceProvider = Provider<Future<String> Function()>((_) => () => rootBundle.loadString('assets/board/core_board.json'))`, `coreVocabProvider = FutureProvider<CoreVocab>` (decodes the source).

JSON shape (Task 3 fills it):
```json
{"version": 1,
 "words":   [{"id": "go", "type": "action", "level": 1, "labels": {"en": "go", "ur": "جانا", "...": "..."}, "symbolAsset": "assets/symbols/go.svg"}],
 "folders": [{"id": "food", "type": "thing", "level": 1, "labels": {"en": "food", "...": "..."}, "symbolAsset": null}],
 "layouts": {"tablet": {"cols": 10, "rows": 6, "pages": {"home": [["go", 0, 2], ["folder:food", 5, 0]], "food": [["home", 0, 0], ["apple", 0, 1]]}},
             "phone":  {"cols": 8,  "rows": 4, "pages": {"home": [], "food": []}}}}
```

- [ ] **Step 1: Write failing tests** (inline fixture JSON in the test): parses words/folders/layouts; `label('ur', ChildGender.girl)` picks `f`, `boy`/null picks `m`; missing `fr` → `en`; `toCard(gender: girl)` has the `f` labels and passes recordings through; `firstFreeSlot` skips (0,0) home and occupied cells, and returns null on a full 2×1 page.
- [ ] **Step 2: Run** `flutter test --concurrency=1 test/models/core_vocab_test.dart` → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: core vocabulary model and loader`.

### Task 3: Core vocabulary content (words, translations, layouts)

**Files:**
- Create: `assets/board/core_board.json`, `test/assets/core_board_test.dart`
- Modify: `pubspec.yaml` only if `assets/board/` is not already listed (it is).

**Interfaces:**
- Consumes: `CoreVocab.fromJson` (Task 2), `default_board.json`.
- Produces: the asset every later task renders. Word ids are kebab-case English (`go`, `all-done`, `what`).

Content rules:
- About 200 words: ~50 core words + 9 folders (food, drinks, places, people, school, feelings, body, play, time) with folder words, plus a phone-only `more-words` folder holding the core words that don't fit the phone home.
- Core word choice comes from public core-vocabulary research word lists (e.g. Project Core's universal core, Banajee et al. 2003). Use the words only; design the positions fresh. Group by type (people/pronouns, actions, describing, little words, questions, social) in column bands so colours form calm blocks.
- If a word means the same as a Simple-board card (`eat`, `drink`, `water`, `more`, `all-done`, `play`, `help`, `stop`, `toilet`, `happy`, `sad`, `angry`, `scared`, `tired`, `outside`, `ball`, `book`, `music`, `tv`, …), reuse that card's **id and its exact labels** (so recordings and tap counts are shared).
- Labels in all 5 languages. Gender forms `{"m","f"}` only where the word changes with the speaker's gender in ur/ar/fr/es (e.g. tired, ready, happy in fr/es). English is never gendered. Arabic style matches `default_board.json` (simple, Gulf-friendly). Mark nothing as reviewed: Adil checks Urdu later; ar/fr/es need native review before store release.
- `symbolAsset`: reuse an existing `assets/symbols/*.svg` where one fits; everything else `null` for now (Task 4 adds pictures).
- Levels (home page entries, folders count): tablet level 1 = 24 entries, ≤2 = 40, ≤3 = 60. Phone level 1 = 16 (12 words + 4 folders: food, drinks, play, people), ≤2 = 24, ≤3 = 32. Folder page words: level 1 unless clearly advanced.

- [ ] **Step 1: Write failing tests** in `test/assets/core_board_test.dart` (load file with `File('assets/board/core_board.json')`):
  - parses; `180 <= words.length <= 230`; folder ids = the 9 + `more-words`.
  - every word: all 5 languages present and non-empty; gendered labels have non-empty `m` and `f`; `en` never gendered.
  - for each layout: tablet 10×6, phone 8×4; every entry in bounds; no two entries on one page share a cell; every `ref` resolves; every folder page has `home` at (0,0); every folder page is reachable from `home` (a `folder:<id>` entry on home); `more-words` appears only in the phone layout.
  - every word appears on at least one page in **each** layout.
  - level counts on `home` (entries whose word/folder `level <= n`): tablet 24 / 40 / 60; phone 16 / 24 / 32; phone level-1 folder buttons are exactly food, drinks, play, people.
  - shared ids: every word id that is also a `default_board.json` card id has identical labels in all 5 languages.
  - every non-null `symbolAsset` exists on disk.
- [ ] **Step 2: Run** `flutter test --concurrency=1 test/assets/core_board_test.dart` → FAIL (no file).
- [ ] **Step 3: Write the JSON** to the content rules.
- [ ] **Step 4: Run** → PASS; also run `python3 tools/split_voice_clips.py lists --out /tmp/bolo-voice-check` and confirm it prints ~200+ words per language and `.f` lists for gendered languages.
- [ ] **Step 5: Commit** `feat: core-word vocabulary (5 languages, tablet + phone layouts)`.

### Task 4: Mulberry symbols for core words

**Files:**
- Create: `assets/symbols/<word-id>.svg` (about 150-200 files)
- Modify: `assets/board/core_board.json` (`symbolAsset`), `ATTRIBUTION.md`, `test/assets/core_board_test.dart`

**Interfaces:**
- Consumes: Task 3 asset. Mulberry list: `https://raw.githubusercontent.com/mulberrysymbols/mulberry-symbols/HEAD/scripts/data/symbol-info-en.csv` (column 2 = symbol name); file: `https://raw.githubusercontent.com/mulberrysymbols/mulberry-symbols/HEAD/EN/<url-encoded name>.svg`.
- Produces: `symbolAsset` set for every word with a fitting Mulberry symbol. Small words (pronouns, `that`, `not`, `yes`, `all`, `here`, `there`, `again`, `different`, …) stay `null` (word on colour, Adil's decision).

- [ ] **Step 1: Add failing assertion** to `core_board_test.dart`: at least 120 words have a `symbolAsset`; every `type: thing` word has one.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Download** each chosen SVG into a scratch dir, run `python3 tool/inline_svg_styles.py <file>` on each, copy to `assets/symbols/<word-id>.svg` (don't overwrite existing Simple-board symbols), set `symbolAsset`. Pick only symbols that read clearly for a 6-12 year old; prefer gender-neutral variants. Add a "Core-word board" paragraph to `ATTRIBUTION.md` (count of symbols, same CC-BY-SA notice, renamed not modified apart from inlined styles).
- [ ] **Step 4: Run** `flutter test --concurrency=1 test/assets/core_board_test.dart test/guards/svg_no_css_test.dart` → PASS.
- [ ] **Step 5: Commit** `feat: Mulberry symbols for core words`.

### Task 5: Word-type colours, text-only tiles, empty slots

**Files:**
- Create: `lib/features/board/empty_slot.dart`
- Modify: `lib/theme.dart`, `lib/features/board/card_tile.dart`
- Test: `test/features/card_tile_test.dart` (create)

**Interfaces:**
- Consumes: `WordType` (Task 2).
- Produces:
  - `BoloTheme.wordType` : `Map<WordType, Color>` = people `0xFFF3E3A6`, action `0xFFCFE3C2`, describe `0xFFC9DBEC`, thing `0xFFF2D2B3`, social `0xFFF0CFDA`, question `0xFFDCD0EA`, little `0xFFE3E0D8`.
  - `CardTile(..., Color? fill)`: background `fill ?? BoloTheme.card` (pressed state unchanged). When the card has no photo and no symbol, the label is centred, `fontSize: 24`, `maxLines: 2`, and no image area.
  - `class EmptySlot extends StatelessWidget` (`const EmptySlot({super.key})`): takes the full cell, draws nothing, ignores taps.

- [ ] **Step 1: Write failing tests:** every `BoloTheme.wordType` colour has WCAG contrast ≥ 4.5 against `BoloTheme.text` (compute `(L1+0.05)/(L2+0.05)` with `computeLuminance()`); a text-only card shows its label and no `SvgPicture`; `fill` colour is the tile background; `EmptySlot` has no `GestureDetector`.
- [ ] **Step 2: Run** `flutter test --concurrency=1 test/features/card_tile_test.dart` → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** it plus `test/features/board_screen_test.dart` → PASS.
- [ ] **Step 5: Commit** `feat: word-type colours, text-only tiles and empty slots`.

### Task 6: Simple board keeps positions when a card is hidden

**Files:**
- Modify: `lib/features/board/board_screen.dart:25-26` and the `itemBuilder`
- Test: `test/features/board_screen_test.dart`

**Interfaces:**
- Consumes: `EmptySlot` (Task 5).

- [ ] **Step 1: Write failing test** `hiding a card leaves a blank slot, other cards keep their spot`: pump the board, record `tester.getTopLeft(find.text('drink'))`, hide `eat` via `boardNotifierProvider.notifier.toggleHidden('eat')` (inside `runAsync`, bounded pumps), pump, `eat` label gone and `drink` top-left unchanged.
- [ ] **Step 2: Run** → FAIL (drink moves into eat's spot).
- [ ] **Step 3: Implement:** `itemCount` = all cards; hidden card → `EmptySlot()`.
- [ ] **Step 4: Run** `flutter test --concurrency=1 test/features/board_screen_test.dart` → PASS (existing "hides hidden ones" test still passes).
- [ ] **Step 5: Commit** `fix: hidden Simple-board cards leave a blank slot instead of shifting cards`.

### Task 7: Speech: female clips, wait-for-completion, speak a sentence

**Files:**
- Modify: `lib/services/speech_service.dart`, `lib/services/recording_player.dart`, `lib/features/board/board_providers.dart` (`speakAndCount`), `test/support/fakes.dart`
- Test: `test/services/speech_service_test.dart`

**Interfaces:**
- Produces:
  - `Tts.speakAndWait(String text)` (adapter: `awaitSpeakCompletion(true)`, speak, `awaitSpeakCompletion(false)`).
  - `RecordingPlayer.playAndWait(String absolutePath)` and `playAssetAndWait(String assetKey)` (adapter: play, then `onPlayerComplete.first` with a 10 s timeout so it can never hang).
  - `SpeechService.speakCard(SymbolCard card, {required String language, bool female = false})`: when `female`, bundled clip `assets/voice/<lang>/<id>.f.mp3` is tried before `<id>.mp3`. Recording and TTS steps unchanged.
  - `SpeechService.speakSentence(List<SymbolCard> cards, {required String language, bool female = false})`: empty → nothing. `stopAll()` first. If `languageAvailable(language)` (a throw counts as false) → one `speakText` of the labels (`labels[language] ?? labels['en']`) joined with a space. Else each card through the same chain as `speakCard` but awaiting completion (`speakAndWait`/`playAndWait`/`playAssetAndWait`), with a 300 ms gap between words.
  - Constructor gains `Future<void> Function(Duration) delay = Future.delayed` (tests pass a recorder).
  - `BoardNotifier.speakAndCount(SymbolCard card, {bool female = false})`.
  - Fakes: `FakeTts.speakAndWait` records `speakWait:<text>`; `FakePlayer.playAndWait`/`playAssetAndWait` record `playWait:`/`assetWait:`.
- Keep one private chain (`_speakCard(..., {required bool wait})`) used by both paths; don't duplicate it.

- [ ] **Step 1: Write failing tests:** female prefers `eat.f.mp3` when listed in the bundled-clip set, falls back to `eat.mp3`; `speakSentence` with voice available → TTS calls end with `speak:I want go` and one `stop`; voice unavailable (`unavailable.add('ur-PK')`) with a recording on word 1 and a clip on word 2 → `playWait:…`, `assetWait:…` in order with one 300 ms delay recorded between; `isLanguageAvailable` throwing → word-by-word path, no exception; empty list → no calls.
- [ ] **Step 2: Run** `flutter test --concurrency=1 test/services/speech_service_test.dart` → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS, plus full suite.
- [ ] **Step 5: Commit** `feat: speak a whole sentence, girl voice clips`.

### Task 8: Sentence state and sentence bar

**Files:**
- Create: `lib/features/core_board/sentence.dart`, `lib/features/core_board/sentence_bar.dart`
- Test: `test/features/sentence_bar_test.dart`

**Interfaces:**
- Produces:
  - `const maxSentenceWords = 20`; `class SentenceNotifier extends Notifier<List<SymbolCard>>` with `add(SymbolCard)` (ignored when full), `deleteLast()`, `clear()`; `final sentenceProvider = NotifierProvider<SentenceNotifier, List<SymbolCard>>(SentenceNotifier.new)`.
  - `SentenceBar({required List<SymbolCard> words, required String language, required VoidCallback onSpeak, required VoidCallback onDeleteLast, required VoidCallback onClear, required Widget trailing})`: horizontal scrolling strip of word chips (small symbol/photo + label, label only when no picture), tapping the strip calls `onSpeak`; icon buttons `Icons.play_arrow_rounded` (Semantics "Speak"), `Icons.backspace_outlined` ("Delete last word"), `Icons.close_rounded` ("Clear"); `trailing` holds the grown-up gate. Follows ambient `Directionality`.

- [ ] **Step 1: Write failing tests:** notifier add/deleteLast/clear and the 20-word cap; bar shows labels in order; each button and a strip tap fire their callback; rebuilding with `language: 'ar'` shows Arabic labels and, under `Directionality(rtl)`, the first word sits right of the second.
- [ ] **Step 2: Run** `flutter test --concurrency=1 test/features/sentence_bar_test.dart` → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: sentence bar`.

### Task 9: Core board screen

**Files:**
- Create: `lib/features/core_board/core_board_screen.dart`
- Test: `test/features/core_board_screen_test.dart` (small fixture vocab via `coreVocabSourceProvider` override; phone surface 800×360)

**Interfaces:**
- Consumes: Tasks 1-2, 5, 7, 8; `HoldToOpen` + `ParentScreen` (gate, as in `BoardScreen.gateSlot`); `boardNotifierProvider`.
- Produces: `class CoreBoardScreen extends ConsumerStatefulWidget`; `final clockProvider = Provider<DateTime Function()>((_) => DateTime.now)` (test override).

Behaviour:
- Grid class fixed once from `MediaQuery.sizeOf(context)` on first build (later size changes ignored).
- `Directionality` is RTL when `activeLanguage` is `ur` or `ar` (grid and bar mirror together).
- Layout: `SentenceBar` (trailing = gate) above a fixed `rows × cols` grid built from `Row`/`Expanded` (no scrolling). Each cell: the page entry at (row,col), a custom photo word placed there, or `EmptySlot`.
- Word cell: `EmptySlot` when `word.level > board.coreLevel` or id in `board.core.hiddenIds`; else `CardTile(card: word.toCard(gender: board.childGender, recordings: board.recordingsFor(id)), fill: BoloTheme.wordType[word.type], language: board.activeLanguage)`.
- Folder cell (`folder:<id>`): `EmptySlot` when above level; else a `CardTile` built from the folder (type colour); tap opens that page.
- `home` cell: tile with `Icons.home_outlined`, Semantics "Home"; tap returns home.
- Custom photo words (`board.core.customWords` with `folderId == page`): at their slot for this grid class; without one, the first free slot in creation order (`firstFreeSlot`, not persisted).
- Word tap (ignored if `clock() < ignoreUntil`): `speakAndCount(card, female: gender == girl)`, `sentenceProvider.add(card)`, and on a folder page go home. Every page change sets `ignoreUntil = clock() + 300 ms`.
- Bar: speak → `speechService.speakSentence(sentence, language, female)`; delete last; clear.

- [ ] **Step 1: Write failing tests:**
  - words render at their cells: word at (0,1) is left of (0,2); with `activeLanguage: 'ar'` it is right of it.
  - **positions never move:** top-left of a level-1 word is identical at `coreLevel` 1, 2, 3, and after another word is hidden; a level-2 word is absent at level 1.
  - folder flow: tap folder → its word and the home tile show; tap the word → `FakeTts`/`FakePlayer` got it, sentence has it, back on home.
  - ghost tap: a word tap within 300 ms of opening a folder does nothing (fake clock); after 301 ms it speaks.
  - gender: `childGender: girl` shows the `f` label and speaks with `female: true` (bundled `.f.mp3` in fake clip set).
  - missing label: a custom photo word with only `en` shows the English label in `ar` and speaks it.
  - grid class fixed: change `tester.view.physicalSize` to a tablet size and pump → still the 8×4 phone grid.
- [ ] **Step 2: Run** `flutter test --concurrency=1 test/features/core_board_screen_test.dart` → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS, plus full suite.
- [ ] **Step 5: Commit** `feat: core-word board screen`.

### Task 10: Board routing + orientation

**Files:**
- Modify: `lib/app.dart`, `ios/Runner/Info.plist` (iPhone `UISupportedInterfaceOrientations`: add `UIInterfaceOrientationLandscapeLeft`, `UIInterfaceOrientationLandscapeRight`)
- Create: `lib/features/board_home.dart`
- Test: `test/features/board_home_test.dart`

**Interfaces:**
- Produces: `List<DeviceOrientation> orientationsFor(BoardStyle style)` (simple → `[portraitUp]`; core → `[landscapeLeft, landscapeRight]`); `class BoardHome extends ConsumerWidget` → `CoreBoardScreen` when `boardStyle == core`, else `BoardScreen`; loading → `SizedBox.expand()`; applies `SystemChrome.setPreferredOrientations(orientationsFor(style))` whenever the style changes (`ref.listen`) and once on first data. `BoloApp.home = const BoardHome()`. `main.dart`'s initial portrait lock stays.

- [ ] **Step 1: Write failing tests:** `orientationsFor` values; `BoardHome` shows `CoreBoardScreen` for a core board and `BoardScreen` for simple; switching style via the notifier calls `SystemChrome.setPreferredOrientations` with landscape (capture through `TestDefaultBinaryMessengerBinding` platform channel `SystemChrome.setPreferredOrientations`).
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS; `plutil -lint ios/Runner/Info.plist` OK.
- [ ] **Step 5: Commit** `feat: open the chosen board in its orientation`.

### Task 11: Parent mode: board, level, gender

**Files:**
- Modify: `lib/features/board/board_providers.dart`, `lib/features/parent/parent_screen.dart`
- Test: `test/features/board_providers_test.dart`, `test/features/parent_screen_test.dart`

**Interfaces:**
- Produces on `BoardNotifier`: `setBoardStyle(BoardStyle)`, `setChildGender(ChildGender)`, `setCoreLevel(int)` (clamped 1..3); each persists through `_update`.

UI (top of the parent list, before "Board language"):
- "Board": `SegmentedButton<BoardStyle>` — "Simple" / "Core words".
- Choosing Core words when `childGender == null` first shows a dialog: title "Is your child a boy or a girl?", body "Bolo uses this for word forms in Urdu, Arabic, French and Spanish.", buttons "Boy" / "Girl" / "Cancel". Cancel keeps Simple.
- When core: "Level" `SegmentedButton<int>` 1/2/3 with helper "More words appear as your child learns. Words never move." and "Child" `SegmentedButton<ChildGender>` Boy/Girl.
- The existing per-category Simple card list shows only when the style is simple (Task 12 adds the core list).

- [ ] **Step 1: Write failing tests:** notifier setters persist (reload store → same values; level 5 → 3); widget: tapping "Core words" shows the dialog, "Girl" → style core + gender girl; "Cancel" → still simple; level segment changes `coreLevel`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: parent settings for the core board`.

### Task 12: Parent mode: hide, record, add photo words (shared recordings)

**Files:**
- Modify: `lib/features/board/board_providers.dart`, `lib/features/parent/parent_screen.dart`, `lib/features/parent/add_card_sheet.dart`, `lib/features/parent/record_sheet.dart` (only as needed to accept a core word as a `SymbolCard`)
- Test: `test/features/board_providers_test.dart`, `test/features/parent_screen_test.dart`, `test/features/core_board_screen_test.dart`

**Interfaces:**
- Consumes: `CoreVocab`, `firstFreeSlot`, `GridClass`, `gridClassFor`.
- Produces on `BoardNotifier`:
  - `toggleCoreHidden(String id)`.
  - `setRecording` / `removeRecording` keep their signatures; when no Simple card has the id they write `core.recordings[id]` (shared ids update the Simple card, so both boards hear it).
  - `Future<bool> addCoreCustomWord({required String folderId, required String label, required String photoPath, required GridClass grid, required CoreVocab vocab})`: id `custom-<microseconds>`, labels `{'en': label}`, slot = `firstFreeSlot` on that folder page for `grid` (taken = other custom words' slots for `grid`), stored in `slots[grid]`; returns false (nothing saved) when the folder is full.

UI when core: a list grouped by "Home" then each folder (vocab order), each row = label (active language, gender-resolved), mic (opens the record sheet for `word.toCard(...)`), hide switch (`toggleCoreHidden`). An "Add photo word" button opens a folder picker then the existing add-card flow; on save calls `addCoreCustomWord`; false → SnackBar "This folder is full."

- [ ] **Step 1: Write failing tests:** recording on shared id `eat` lands on the Simple card; on core-only `go` lands in `core.recordings`; `toggleCoreHidden` flips; `addCoreCustomWord` takes the first free cell and returns false on a full fixture folder; **restore case:** a custom word with only a `tablet` slot renders on the phone grid in a free cell that no vocab entry uses (core_board_screen_test); parent list shows core words and the hide switch hides the word on the core board.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS, plus full suite.
- [ ] **Step 5: Commit** `feat: hide, record and add photo words on the core board`.

### Task 13: Backup and insights know the core board

**Files:**
- Create: `lib/models/label_index.dart`
- Modify: `lib/services/backup_service.dart` (`_reanchor` path re-pointing also for `core.customWords[].photoPath`), `lib/features/parent/insights_section.dart` (`_labelIndex`), `lib/services/insights_pdf.dart`
- Test: `test/services/backup_service_test.dart`, `test/models/label_index_test.dart`, existing insights tests

**Interfaces:**
- Produces: `Map<String,String> labelIndex(Board board, CoreVocab? vocab, String language)`: Simple cards, then core custom words, then vocab words (gender-resolved by `board.childGender`) not already present; label `language` → `en` → id. `insights_section.dart` uses it with `ref.watch(coreVocabProvider).value`; `insights_pdf.dart` takes an optional `CoreVocab? vocab` and calls it with `'en'`.

- [ ] **Step 1: Write failing tests:** backup round trip of a v4 board with `boardStyle: core`, gender, level, a core custom word with a photo and a core-only recording → restored board equal, photo path re-pointed to the new docs dir and the file exists; `labelIndex` resolves a core word id, a gendered word for a girl, and a custom word.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS, plus full suite.
- [ ] **Step 5: Commit** `feat: backups and insights cover the core board`.

### Task 14: Guards, Maestro flow, device check

**Files:**
- Modify: `test/guards/child_board_telemetry_guard_test.dart` (scan `lib/features/core_board/` too)
- Create: `.maestro/core-board-smoke.yaml`

- [ ] **Step 1:** Extend the guard; run it → PASS.
- [ ] **Step 2: Write** `.maestro/core-board-smoke.yaml` (built with `--dart-define=BOLO_GATE_MS=800`, `clearState: true`): hold the gate, choose "Core words", "Girl", back; tap two home words, open "food", tap a food word; assert the sentence shows all three and the home grid is back; tap "Delete last word", then "Clear".
- [ ] **Step 3: Run** on Android phone AVD `bolo` (landscape) and an Android tablet AVD (create `bolo-tablet`, Pixel Tablet, API 36, if missing) → pass on both. iOS: iPhone 17 simulator (latest iOS runtime, never 18.x) and one iPad, run the same flow.
- [ ] **Step 4: Manual check** in Urdu and Arabic: grid and sentence bar mirrored, girl forms shown; Simple board after switching back: portrait, positions unchanged.
- [ ] **Step 5: Commit** `test: core-board guard and Maestro smoke flow`.

---

## After the plan

- Whole-branch review, then merge `feature/core-board` into main (Adil approves the push).
- Voice clips: `python3 tools/split_voice_clips.py lists --out ~/Desktop/bolo-voice`; Adil records on freevoicereader.com (`tools/VOICE_SETUP.md`).
- Update the Bolo memory file.
