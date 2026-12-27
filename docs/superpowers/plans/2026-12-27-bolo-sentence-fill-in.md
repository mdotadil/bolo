# Bolo Whole Sentences (Fill-in) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The core board's sentence bar shows and speaks a whole sentence ("I want to go to the park") built from the tapped tiles, by rewrite rules or by an on-device model, picked by a parent switch.

**Architecture:** Tiles stay the source of truth. One provider, `fillLineProvider`, answers "what will Speak say" for the engine picked in `settings.json`, and both the new text line in the bar and Speak read it. The rules engine is a pure function over per-language JSON rule files. The AI engine sits behind a `FillModel` seam so only one file imports the plugin and every test uses a fake.

**Tech Stack:** Flutter 3.44.2, Dart 3.12.2, Riverpod 2.6, flutter_tts. Part B only: `flutter_edge_ai` + `flutter_edge_ai_litertlm`, Gemma 3 1B `.litertlm`.

**Spec:** `docs/superpowers/specs/2026-12-27-bolo-sentence-fill-in-design.md`

**Branch:** `feature/sentence-fill-in` (on top of `feature/core-board` 8894a18), worktree `.claude/worktrees/sentence-fill-in`. Local commits only.

## Global Constraints

- Bolo's Android `minSdk` does not change. iOS deployment target stays 15.0. Flutter stays 3.44.2 (the CI pin).
- New dependencies: none in Part A. Part B adds only `flutter_edge_ai` and `flutter_edge_ai_litertlm`.
- Nothing the child tapped leaves the phone. No new analytics events. `test/guards/child_board_telemetry_guard_test.dart` stays green.
- Child screen: no new animations or sounds, no tile moves, and the bar height never changes while tiles are added or removed.
- Speak is never slower than today and never silent. Any engine failure means plain tapped words.
- The model is never loaded at app start.
- The board file stays v4. Backups do not change.
- Run tests with `flutter test --concurrency=1` (without it suites are dropped silently). Run only new and touched test files per task. Run the full suite at Task 5 and Task 10.
- iOS simulator: iPhone 17 only, never an iOS 18 runtime.
- Parent texts: plain short English, like the ones already on the parent screen.
- No push, no merge into another branch, no release upload without Adil saying so.

## Adil's steps

| Step | What | Needed by |
|---|---|---|
| A1 | Check the Urdu sentence list from Task 2 | Before merge |
| A2 | Sign in to Hugging Face, accept the Gemma terms, download `Gemma3-1B-IT_multi-prefill-seq_q4_ekv4096.litertlm` (584 MB) from `litert-community/Gemma3-1B-IT`. Create release tag `models-1` on `mdotadil/bolo`, attach the file, put the Gemma notice line in the release text | Task 10 device run. Tasks 6 to 9 do not wait for it. If you decide not to host the file, say so and Part B stops |
| A3 | Update the hosted privacy copy on the website | After Task 9 |
| A4 | Run on a real Android phone (Android 11+, 64-bit) and an iPhone | Task 10 |

## Review Focus

1. Speak is tapped before the AI answer arrives, or tiles change while it is answering: plain words are spoken and the late answer is dropped. Test in Task 7.
2. The model download fails or is cancelled part way: the setting stays where it was. Test in Task 8.
3. A rule file is missing or is broken JSON: the line is the plain tapped words and nothing throws. Test in Task 4.
4. The language is changed in parent mode with tiles still on the bar: the line is rebuilt in the new language. Test in Task 4.
5. A sentence holds a parent's photo word, or is at the 20-word cap: the photo word uses its own label, the bar height is unchanged and the line scrolls. Tests in Task 1 and Task 4.

---

## Part A: rules

### Task 1: Rules engine

**Files:**
- Create: `lib/features/core_board/fill_rules.dart`
- Test: `test/features/fill_rules_test.dart`

**Interfaces:**
- Consumes: `WordType` from `lib/models/core_vocab.dart`.
- Produces:

```dart
class FillToken {
  const FillToken({required this.id, required this.label, this.type});
  final String id;
  final String label;   // already in the active language and gender
  final WordType? type; // null matches no @type
}

class FillRuleSet {
  static const FillRuleSet empty; // no rules: every sentence passes through
  /// Throws FormatException on a malformed file or an unknown @type.
  factory FillRuleSet.fromJson(Map<String, dynamic> json);
}

String fillWithRules(List<FillToken> tokens, FillRuleSet rules, {required bool female});
```

- [ ] **Step 1: Write the failing tests** in `test/features/fill_rules_test.dart`. Shared fixture (raw string, the file format from the spec):

```dart
const _json = r'''
{"version": 1,
 "sets": {"places": ["park", "zoo"]},
 "rules": [
  {"match": ["i", "want", "go", "#places"], "say": "I want to go to the $4"},
  {"match": ["i", "want", "@action"], "say": "I want to $3"},
  {"match": ["you", "@describe"], "say": {"m": "you are a $2 boy", "f": "you are a $2 girl"}},
  {"match": ["where", "@people"], "say": "$2 where is"},
  {"match": ["more"], "say": "first"},
  {"match": ["more"], "say": "second"}
 ]}''';
FillToken t(String id, [WordType? type]) => FillToken(id: id, label: id == 'i' ? 'I' : id, type: type);
```

One test per line, each asserting `fillWithRules(tokens, rules, female: false)` unless noted:

| Test name | Tokens | Expected |
|---|---|---|
| `a pattern covers the whole sentence` | i, want(action), go(action), park(thing) | `I want to go to the park` |
| `$n reorders` | where(question), mom(people) | `mom where is` |
| `gender picks the f form` (female: true) | you(people), happy(describe) | `you are a happy girl` |
| `gender picks the m form` | you(people), happy(describe) | `you are a happy boy` |
| `first rule in file order wins` | more(describe) | `first` |
| `no rule: labels joined` | water(thing), ball(thing) | `water ball` |
| `empty sentence` | (none) | `` |
| `a pattern shorter than the sentence does not match` | i, want(action), go(action), ball(thing) | `I want go ball` |
| `a pattern longer than the sentence does not match` | i, want(action) | `I want` |
| `a word before the pattern stops the match` | mom(people), i, want(action), go(action) | `mom I want go` |
| `set miss does not match` | i, want(action), go(action), shop(thing) | `I want go shop` |
| `null type matches no @type` | i, want(action), photo(null) | `I want photo` |

Plus: `FillRuleSet.fromJson` throws `FormatException` for `{"rules":[{"match":"oops","say":"x"}]}`, for a rule with `"@nonsense"`, an unknown `#set`, an empty `match`, a `$k` beyond the match length, a blank `say`, and a rule that has a `take` key (the old chained format). `FillRuleSet.empty` passes `i, want` through as `I want`.

- [ ] **Step 2: Run to see them fail.** `flutter test --concurrency=1 test/features/fill_rules_test.dart`. Expected: compile error, `fill_rules.dart` not found.

- [ ] **Step 3: Implement `fill_rules.dart`.** The algorithm the tests do not fully pin:
  - A matcher is a word id, `@<WordType name>`, or `#<set name>` from the file's `sets`.
  - Take the first rule in file order whose match is exactly as long as the sentence and whose matchers all match, word by word. Emit its `say` (the `m` or `f` form when `say` is a map) with each `$k` replaced by the label of the k-th token (1-based). No rule: the labels as tapped. (Amended 2026-12-27 during the build: the first version let short rules fire anywhere and chain with `take`; see the spec, "Changed during the build".)
  - Join emitted parts with one space. No capital letters or punctuation are added.

- [ ] **Step 4: Run to see them pass.** Same command. Expected: all pass. Then `flutter analyze lib/features/core_board/fill_rules.dart`: no issues.

- [ ] **Step 5: Commit.** `git add lib/features/core_board/fill_rules.dart test/features/fill_rules_test.dart && git commit -m "feat: rewrite-rule engine for whole sentences"`

### Task 2: English and Urdu rule files

**Files:**
- Create: `assets/fill/en.json`, `assets/fill/ur.json`
- Modify: `pubspec.yaml` (add `- assets/fill/` under `flutter: assets:`)
- Test: `test/assets/fill_rules_asset_test.dart`

**Interfaces:**
- Consumes: `FillRuleSet.fromJson`, `fillWithRules`, `FillToken` (Task 1); `CoreVocab.fromJson`, `CoreWord.label(language, gender)`, `CoreWord.type`.
- Produces: the two rule files, loaded at runtime by Task 4 as `assets/fill/<language>.json`.

- [ ] **Step 1: Write the failing tests.** Read the real files from disk the way `test/assets/core_board_test.dart` does (`File(path).readAsStringSync()`). A helper builds tokens from word ids with the real vocab: `FillToken(id: word.id, label: word.label(lang, ChildGender.boy), type: word.type)`.

Golden lists `_en` and `_ur` of `(List<String> ids, String expected)`. They must contain these ten each, and grow to at least 30 each:

| ids | en | ur |
|---|---|---|
| i, want, go, park | I want to go to the park | مجھے پارک جانا ہے |
| i, hungry | I am hungry | مجھے بھوک لگی ہے |
| where, mom | where is mom | امی کہاں ہیں |
| i, not, want, milk | I do not want milk | مجھے دودھ نہیں چاہیے |
| open, bottle | open the bottle | بوتل کھولو |
| i, want, eat, apple | I want to eat an apple | مجھے سیب کھانا ہے |
| i, like, play, ball | I like to play ball | مجھے گیند کھیلنا پسند ہے |
| more, water | more water | اور پانی |
| he, tired | he is tired | اسے تھکن ہو رہی ہے |
| i, want, go, toilet | I want to go to the toilet | مجھے ٹوائلٹ جانا ہے |

Tests: `english goldens`, `urdu goldens` (each pair equals `fillWithRules`), `both lists have at least 30 pairs`, and a guard `rule files only name things that exist`: every plain matcher and every id inside `sets` is a word id in `core_board.json`, every `@name` is a `WordType`, every `#name` is defined in that file's `sets`, and every `$k` in a `say` has `k` between 1 and the rule's match length.

- [ ] **Step 2: Run to see them fail.** `flutter test --concurrency=1 test/assets/fill_rules_asset_test.dart`. Expected: fails, `assets/fill/en.json` not found.

- [ ] **Step 3: Write `assets/fill/en.json`** and add the asset folder to `pubspec.yaml`. Cover at least: want or like before an action ("to"), go or come before a place ("to the", but "go home" and "go to school" without "the"), a person before a describing word (am, is, are by person), `not` after a person (do not, am not), where or who before a person or thing ("is"), an action before a countable thing (a, an, the). "more water" must stay "more water".

- [ ] **Step 4: Write `assets/fill/ur.json`.** Urdu puts the verb last and changes the person's form (میں becomes مجھے, وہ becomes اسے), so each pattern says the whole sentence. Use `{"m","f"}` where the verb agrees with the child. Where no rule fits, leave the words as tapped.

- [ ] **Step 5: Run to see them pass.** Same command. Expected: all pass.

- [ ] **Step 6: Write the Urdu list for Adil.** Save the `_ur` pairs as a two-column table (tiles as labelled on the board, sentence) in `docs/superpowers/specs/2026-12-27-urdu-sentences-to-check.md`. This is step A1.

- [ ] **Step 7: Commit.** `git add assets/fill pubspec.yaml test/assets/fill_rules_asset_test.dart docs/superpowers/specs/2026-12-27-urdu-sentences-to-check.md && git commit -m "feat: English and Urdu sentence rules with golden tests"`

### Task 3: The setting

**Files:**
- Modify: `lib/services/settings_store.dart`
- Modify: `lib/features/parent/parent_screen.dart` (`_boardSection`, inside `if (core) ...[`, after the Child control)
- Test: `test/services/settings_store_test.dart`, `test/features/parent_screen_test.dart`

**Interfaces:**
- Produces:

```dart
enum SentenceFill { off, rules, ai }
// Settings gains: final SentenceFill sentenceFill;  default SentenceFill.rules
// JSON key 'sentenceFill' holds the enum name. A missing or unknown value loads as rules.
// SettingsNotifier gains: Future<void> setSentenceFill(SentenceFill value)
```

- [ ] **Step 1: Write the failing tests.**
  - `settings_store_test.dart`: `sentenceFill defaults to rules` (no file, `{}`, and `{"sentenceFill":"nonsense"}` all load `SentenceFill.rules`); `sentenceFill round-trips` (save `off`, load `off`); the existing round-trip test still passes.
  - `parent_screen_test.dart`, with the existing `coreApp()` helper: `whole sentences control shows on the core board` (`find.byKey(const ValueKey('fill-segments'))` finds one, and none with the simple board); `picking Off saves it` (tap `Off`, then `settings.json` in `tmp` holds `"sentenceFill":"off"`).

- [ ] **Step 2: Run to see them fail.** `flutter test --concurrency=1 test/services/settings_store_test.dart test/features/parent_screen_test.dart`. Expected: compile error, `SentenceFill` undefined.

- [ ] **Step 3: Add the field** to `Settings` (constructor, `copyWith`, `fromJson`, `toJson`) and `setSentenceFill` to `SettingsNotifier`, following `setTelemetryEnabled`.

- [ ] **Step 4: Add the control.** A `Text('Whole sentences')`, then a `SegmentedButton<SentenceFill>` with key `ValueKey('fill-segments')` and segments `Off` and `Rules` (the AI segment comes in Task 8), same pattern as `level-segments`. Selected value: `ref.watch(settingsProvider).value?.sentenceFill ?? SentenceFill.rules`. Under it, 12 pt: `Adds small words like "to" and "the" when a sentence is spoken.`

- [ ] **Step 5: Run to see them pass.** Same command. Expected: all pass.

- [ ] **Step 6: Commit.** `git commit -am "feat: Whole sentences setting (Off, Rules)"`

### Task 4: The line in the bar, and Speak

**Files:**
- Create: `lib/features/core_board/fill_providers.dart`
- Modify: `lib/features/core_board/sentence_bar.dart`, `lib/features/core_board/core_board_screen.dart`, `lib/services/speech_service.dart` (`speakSentence`, `_speakSentence`)
- Test: `test/features/sentence_bar_test.dart`, `test/features/core_board_screen_test.dart`, `test/features/board_home_test.dart`, `test/services/speech_service_test.dart`

**Interfaces:**
- Consumes: Tasks 1 and 3; `sentenceProvider`, `boardNotifierProvider`, `coreVocabProvider`, `settingsProvider`.
- Produces:

```dart
// fill_providers.dart
/// Rule file text for a language. null: that language has no file.
final fillRulesSourceProvider = Provider<Future<String?> Function(String language)>(...);
/// Missing or broken file gives FillRuleSet.empty. Never throws.
final fillRulesProvider = FutureProvider.family<FillRuleSet, String>(...);
/// The tiles' labels joined by spaces: what Speak says today.
String plainSentence(List<SymbolCard> cards, String language);
/// Label: the card's label in board.activeLanguage, as tapped (what the chip shows).
/// Type: the vocab word's, or for a photo word its folder's. Unknown id: null type.
List<FillToken> fillTokens(List<SymbolCard> cards, CoreVocab vocab, Board board);
/// What Speak will say. null: the setting is Off (no line, today's bar and speech).
final fillLineProvider = Provider<String?>(...);

// sentence_bar.dart
//   new field: final String? line;      null draws today's bar exactly
//   static const double lineHeight = 24;  total height = height + (line == null ? 0 : lineHeight)
//   the line widget has key ValueKey('sentence-line')

// speech_service.dart
Future<void> speakSentence(List<SymbolCard> cards,
    {required String language, bool female = false, String? text});
```

- [ ] **Step 1: Write the failing tests.**
  - `sentence_bar_test.dart`: `line null: bar is today's height` (`tester.getSize(find.byType(SentenceBar)).height == 84`); `line set: bar is 24 taller with no tiles and with five tiles` (108 both times); `line text shows` (`find.text('I want to go')` inside key `sentence-line`); `empty line still keeps its height`; `a 20-word line does not overflow` (no exception from `tester.takeException()`).
  - `speech_service_test.dart`: `text is spoken as one utterance` (`speakSentence(cards, language: 'en', text: 'I want to go')` gives `tts.calls` containing `speak:I want to go`); `no voice: text is ignored and words play one by one` (with `tts.unavailable.add('ur-PK')` the calls match today's word-by-word test).
  - `core_board_screen_test.dart`: add `settingsStoreProvider.overrideWithValue(SettingsStore(tmp))` and a `fillRulesSourceProvider` override to the `pump` helper. Tests: `line follows the tiles` (rules `{"match":["i","want","@action"],"say":"I want to $3"}`, tap I, want, go: line is `I want to go`; tap delete last: `I want`; tap clear: empty and the key is still there); `Speak says the line` (`tts.calls` contains `speak:I want to go`); `Off: no line and plain speech` (write `{"sentenceFill":"off"}` to `tmp/settings.json` first: no `sentence-line` key, `speak:I want go`); `broken rule file: plain words` (source returns `'{not json'`: line `I want go`, no exception); `no rule file: plain words` (source returns null); `language change rebuilds the line` (the source returns the rules for `en` and null otherwise; with I, want, go on the bar call `setActiveLanguage('ur')` through the notifier: the line is `I want جاتا`, the test vocab's labels); `photo word matches its folder's type and uses its own label` (rule `{"match":["want","@thing"],"say":"$1 the $2"}`, a custom word `Ali` in the food folder tapped after `want`: line is `want the Ali`).
  - `board_home_test.dart`: add the `settingsStoreProvider` override to its pump helper. No new test.

- [ ] **Step 2: Run to see them fail.** `flutter test --concurrency=1 test/features/sentence_bar_test.dart test/features/core_board_screen_test.dart test/features/board_home_test.dart test/services/speech_service_test.dart`. Expected: compile errors for `line`, `text`, `fillRulesSourceProvider`.

- [ ] **Step 3: Implement `fill_providers.dart`.** `fillRulesSourceProvider` loads `assets/fill/<language>.json` with `rootBundle.loadString` and returns null when the asset is missing. `fillLineProvider`: setting `off` gives null; otherwise the plain sentence, or the rules result once vocab, board and rules have loaded. The `ai` value behaves like `rules` until Task 7.

- [ ] **Step 4: Add the line to `SentenceBar`.** A `Column` of today's `Row` (at `height`) and, when `line != null`, a `lineHeight` box: one `Text`, 15 pt, `maxLines: 1`, start-aligned, inside a horizontal `SingleChildScrollView`. It follows the ambient `Directionality`.

- [ ] **Step 5: Wire the screen and speech.** `CoreBoardScreen` watches `fillLineProvider`, passes `line:` to the bar and `text: line` to `speakSentence`. In `_speakSentence`, with a voice, speak `text` when it is not null, otherwise today's joined labels. The no-voice branch is untouched.

- [ ] **Step 6: Run to see them pass.** Same command as Step 2. Expected: all pass.

- [ ] **Step 7: Commit.** `git commit -am "feat: whole-sentence line in the bar, spoken by Speak"` (add the new file first).

### Task 5: Smoke flow and Part A check

**Files:**
- Create: `.maestro/sentence-fill-smoke.yaml`

- [ ] **Step 1: Write the flow.** Same header and steps as `.maestro/core-board-smoke.yaml` up to and including `tapOn: "Girl"`. Then `tapOn: "2"` (level 2, so the places folder shows), `tapOn: "Back"`, then `tapOn` I, want, go, places, park, then `assertVisible: "I want to go to the park"`, `tapOn: "Delete last word"`, `assertVisible: "I want to go"`.

- [ ] **Step 2: Run it** on the Android phone AVD in landscape with `flutter run --dart-define=BOLO_GATE_MS=800`, then `maestro test .maestro/sentence-fill-smoke.yaml`. Expected: all steps pass. On iOS use point taps if text taps land wrong in landscape (known driver problem), or note it as not run.

- [ ] **Step 3: Full check.** `flutter analyze` clean. `flutter test --concurrency=1` green for the whole suite. Run the app on the iPhone 17 simulator, switch to Urdu and girl in parent mode, and look at the line: right-to-left, female forms.

- [ ] **Step 4: Commit and report.** `git add .maestro/sentence-fill-smoke.yaml && git commit -m "test: whole-sentence smoke flow"`. Tell Adil Part A is done and hand over the Urdu list (A1). Part A can ship without Part B.

---

## Part B: AI

### Task 6: Plugin check (gates the rest of Part B)

**Files:**
- Modify: `pubspec.yaml`, `pubspec.lock`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/mdotadil/bolo/MainActivity.kt`, `ios/Podfile`
- Create: `lib/services/ai_support.dart`
- Modify: the spec (write results into its check table)
- Test: `test/services/ai_support_test.dart`

**Interfaces:**
- Produces:

```dart
/// True where the AI engine can run: Android 11+ on arm64, or iOS.
final aiSupportedProvider = FutureProvider<bool>(...);
/// Pure rule behind it, for tests.
bool aiSupportedOn({required bool isAndroid, required bool isIOS, required bool arm64, required int? sdkInt});
```

- [ ] **Step 1: Record the before sizes.** `flutter build apk --release --split-per-abi` and note the size of `app-arm64-v8a-release.apk`. (A worktree needs `android/key.properties` copied from the main checkout for a signed build. Delete the copy after.)

- [ ] **Step 2: Add the plugin.** `flutter pub add flutter_edge_ai flutter_edge_ai_litertlm`. Expected: resolves on Flutter 3.44.2 with core 2.9.0 and engine 1.24.0 or newer. **If pub asks for a newer Flutter or Dart: undo, stop, ask Adil.** Then read the README of the two resolved versions in the pub cache. The API names in Task 8 come from the 2.9.6 README and may differ.

- [ ] **Step 3: Keep the Android minimum.** Build the release APK. If the manifest merger fails on `minSdkVersion`, add `<uses-sdk tools:overrideLibrary="..."/>` to the main manifest with exactly the library names the error lists. Do not touch `minSdk`.

- [ ] **Step 4: iOS linkage.** In `ios/Podfile` change `use_frameworks!` to `use_frameworks! :linkage => :static`. `flutter build ios --simulator` for the iPhone 17 simulator (on this Mac the simulator build has needed `ARCHS=arm64`). **If it fails because of static linkage: stop, ask Adil.**

- [ ] **Step 5: `ai_support.dart` with its test.** Test `aiSupportedOn`: Android arm64 SDK 30 true; SDK 29 false; Android non-arm64 SDK 34 false; SDK null false; iOS true; neither false. The provider reads the ABI with `Abi.current() == Abi.androidArm64` (`dart:ffi`) and the SDK level over a `MethodChannel('bolo/device')` method `sdkInt`, answered in `MainActivity.kt` with `Build.VERSION.SDK_INT`. No new package for this.

- [ ] **Step 6: Old Android.** Install the lowest arm64-v8a system image below API 30 that `sdkmanager --list` offers (API 28 expected), make an AVD, run the release build and `.maestro/core-board-smoke.yaml`. **If the app does not start or the flow fails there: the AI half is dropped.** Delete the AVD and image afterwards (disk).

- [ ] **Step 7: 32-bit.** `flutter build apk --release` (fat APK), then `unzip -l` it: `lib/armeabi-v7a/libflutter.so` and `libapp.so` are present, and the plugin's `.so` files are only under `lib/arm64-v8a/`. **If the 32-bit build fails: the AI half is dropped.**

- [ ] **Step 8: After sizes.** Rebuild as in Step 1 and compare. **If the arm64 APK grew by more than 30 MB: stop, ask Adil.**

- [ ] **Step 9: Write the results** into the spec's check table (pass or fail, versions, sizes). If the half is dropped: discard this task's own uncommitted changes (nothing else is uncommitted at this point), commit only the spec change, report to Adil, and skip Tasks 7 to 9 and the device run in Task 10.

- [ ] **Step 10: Commit.** `git add -A && git commit -m "build: add flutter_edge_ai behind a support check, Android minimum unchanged"`

### Task 7: AI seam, guard and crash marker (fake model only)

**Files:**
- Create: `lib/features/core_board/fill_ai.dart`
- Modify: `lib/features/core_board/fill_providers.dart` (`fillLineProvider`), `lib/services/settings_store.dart`, `lib/main.dart`
- Test: `test/features/fill_ai_test.dart`, `test/features/core_board_screen_test.dart`, `test/services/settings_store_test.dart`, `test/support/fakes.dart` (add `FakeFillModel`)

**Interfaces:**
- Consumes: `fillLineProvider`, `plainSentence` (Task 4), `SentenceFill.ai` (Task 3).
- Produces:

```dart
// fill_ai.dart: no plugin import in this file
abstract class FillModel {
  Future<bool> isInstalled();
  /// Downloads the model. onProgress gets 0 to 100. Throws when it fails or is cancelled.
  Future<void> install(void Function(int percent) onProgress);
  Future<void> remove();
  /// One answer. Loads the model on first use. Throws on any failure.
  Future<String> answer({required String system,
      required List<(String words, String sentence)> shots, required String words});
}
final fillModelProvider = Provider<FillModel>((ref) => throw UnimplementedError('override in main'));

({String system, List<(String, String)> shots}) fillPrompt(String language);
/// First line, trimmed. null when empty or longer than 2 * tiles + 6 words.
String? guardAnswer(String raw, int tiles);

class AiFillRequest { final String key; final String language; final String words; final int tiles; }
/// null: the setting is not AI, or the bar is empty.
final aiFillRequestProvider = Provider<AiFillRequest?>(...);
class AiFill { final String key; final String text; }
const aiFillPause = Duration(milliseconds: 400);
final aiFillProvider = NotifierProvider<AiFillNotifier, AiFill?>(AiFillNotifier.new);

// settings_store.dart: Settings gains  bool aiLoading (key 'aiLoading', default false)
//                                      bool aiFellBack (key 'aiFellBack', default false)
// SettingsNotifier gains: Future<void> setAiLoading(bool v);  Future<void> clearAiFellBack();
/// aiLoading true means the last model load killed the app: back to rules, with a note.
Settings recoverFromAiCrash(Settings s);
```

- [ ] **Step 1: Write the failing tests.** `FakeFillModel` in `fakes.dart`: `answer` returns a `Completer`'s future the test completes, records each call, and has `fail`, `installFails` and `installed` switches. Tests in `fill_ai_test.dart` (a `ProviderContainer` with settings set to `ai`, real `sentenceProvider`):

| Test | Assert |
|---|---|
| `before the answer the line is the plain words` | after adding I, want, go: `fillLineProvider` is `I want go` |
| `the answer replaces the line` | after `aiFillPause` and completing with `I want to go.`: line is `I want to go.` |
| `a stale answer is dropped` | add a tile while answering, complete the first call: line is still the new plain words |
| `a failing model gives plain words` | `fail = true`: line plain, no exception, `aiLoading` false afterwards |
| `the guard rejects a long answer` | completing with 11 words for 2 tiles: line plain |
| `setting not AI: the model is never called` | settings `rules`: `model.calls` empty after the pause |
| `one answer at a time` | three quick tile changes: at most one call in flight, and the last call's `words` are the newest tiles |
| `the marker is set during the first load and cleared after` | `settings.json` holds `"aiLoading":true` while the first call is pending, false after it completes |
| `guardAnswer` | `('I want to go.\nExtra', 3)` gives `I want to go.`; `('  ', 1)` gives null; 10 words for 2 tiles pass, 11 give null |
| `fillPrompt` | English system text equals the spec appendix with `{lang}` as `English`; each of en, ur, ar, fr, es has exactly three shots |

  In `core_board_screen_test.dart` (add a `fillModelProvider` override to the pump helper): `AI on, answer pending: Speak says the plain words` (settings `ai`, tap I, want, go, pump `aiFillPause`, tap Speak before completing: `tts.calls` contains `speak:I want go`).

  In `settings_store_test.dart`: `recoverFromAiCrash` turns `Settings(sentenceFill: ai, aiLoading: true)` into rules, `aiLoading` false, `aiFellBack` true, and returns other settings unchanged.

- [ ] **Step 2: Run to see them fail.** `flutter test --concurrency=1 test/features/fill_ai_test.dart test/features/core_board_screen_test.dart test/services/settings_store_test.dart`. Expected: compile error.

- [ ] **Step 3: Implement.** `fillPrompt` holds the spec appendix text and examples for en, ur and ar word for word. Write three fr and three es examples on the same three shapes (want plus verb plus thing, you plus feeling, where plus thing). `AiFillNotifier.build()` listens to `aiFillRequestProvider`: a null request clears the state; a new request waits `aiFillPause`, then calls the model. Requests run one at a time, and when one finishes only the newest waiting request runs. An answer is kept only if its key is still the current request's key and `guardAnswer` accepts it. Set `aiLoading` before the first `answer` call of the session and clear it when that call returns or throws. `fillLineProvider` in AI mode returns the `AiFill` text when its key matches, otherwise the plain sentence. Request key: language, gender and the tile ids.

- [ ] **Step 4: Crash recovery in `main()`.** Right after `settingsStore.load()`: apply `recoverFromAiCrash` and save if it changed anything. Do not create or load any model here.

- [ ] **Step 5: Run to see them pass.** Same command. Expected: all pass.

- [ ] **Step 6: Commit.** `git add -A && git commit -m "feat: AI sentence seam with guard and crash-loop marker"`

### Task 8: The real model and the download in parent settings

**Files:**
- Create: `lib/services/edge_ai_fill_model.dart` (the only file that imports the plugin)
- Modify: `lib/main.dart` (override `fillModelProvider`), `lib/features/parent/parent_screen.dart`
- Test: `test/features/parent_screen_test.dart`

**Interfaces:**
- Consumes: `FillModel`, `fillModelProvider` (Task 7), `aiSupportedProvider` (Task 6), `setSentenceFill`, `clearAiFellBack`.
- Produces:

```dart
const aiModelFile = 'Gemma3-1B-IT_multi-prefill-seq_q4_ekv4096.litertlm';
const aiModelUrl = 'https://github.com/mdotadil/bolo/releases/download/models-1/$aiModelFile';
class EdgeAiFillModel implements FillModel { ... }
```

- [ ] **Step 1: Write the failing tests** in `parent_screen_test.dart`, with `FakeFillModel` and an `aiSupportedProvider` override:

| Test | Assert |
|---|---|
| `AI is greyed out on an unsupported phone` | supported false: tapping `AI` changes nothing, and `AI needs a newer phone.` shows |
| `first pick asks before downloading` | supported true, not installed: tapping `AI` shows a dialog with `Download the AI model?` and `About 600 MB. Wi-Fi recommended.` |
| `download success switches to AI` | tap `Download`, let `install` finish: `settings.json` holds `"sentenceFill":"ai"` |
| `download failure leaves the setting` | `install` throws: setting unchanged, `Download failed. Whole sentences is unchanged.` shows |
| `cancel leaves the setting` | tap `Cancel`: `install` never called |
| `already installed: no dialog` | installed true: tapping `AI` saves `ai` at once |
| `remove deletes and goes back to Rules` | tap key `ai-remove`: `remove` called, setting is `rules` |
| `the fell-back note shows once` | `aiFellBack` true: `AI stopped the app last time, so Whole sentences is back on Rules.` shows; tapping `OK` clears the flag |

- [ ] **Step 2: Run to see them fail.** `flutter test --concurrency=1 test/features/parent_screen_test.dart`.

- [ ] **Step 3: Parent UI.** Add the `AI` segment to `fill-segments`, enabled only when `aiSupportedProvider` is true. Download progress is a `LinearProgressIndicator` (key `ai-download-progress`) in the dialog. `Remove AI model` is a `TextButton` (key `ai-remove`) shown when the model is installed.

- [ ] **Step 4: `EdgeAiFillModel`.** Use the plugin as its resolved README says. From the 2.9.6 README:
  - Register the engine once, lazily, inside this class, never in `main()`: `FlutterEdgeAi.initialize(inferenceEngines: const [LiteRtLmEngine()])`.
  - Install: `FlutterEdgeAi.installModel(modelType: ModelType.gemmaIt, fileType: ModelFileType.litertlm).fromNetwork(aiModelUrl).withProgress(...).install()`. `fileType` must be `litertlm` or the wrong engine is picked.
  - Answer: `getActiveModel(maxTokens: 1024)` once and keep it (1024 is the smallest context the engine takes). A fresh chat per answer with temperature 0, top-k 1 and an output cap of 48 tokens; the system text, then the shots as alternating user and model messages, then the words. Every user message needs `isUser: true`, or the answer comes back empty.
  - `remove` deletes the installed model through the plugin's own call.

- [ ] **Step 5: Wire it.** In `main.dart` add `fillModelProvider.overrideWithValue(EdgeAiFillModel())`. Constructing it must not touch the plugin.

- [ ] **Step 6: Run to see them pass.** Same command. Then `flutter analyze`. Expected: clean.

- [ ] **Step 7: Commit.** `git add -A && git commit -m "feat: on-device AI sentences with a parent-started model download"`

### Task 9: Texts

**Files:**
- Modify: `assets/legal/privacy.txt`, `docs/legal/privacy.txt`, `lib/services/app_channel.dart` (comment), `lib/main.dart` (comment), `android/app/src/main/AndroidManifest.xml` (INTERNET comment), `ATTRIBUTION.md`, `lib/features/parent/about_page.dart`
- Test: `test/features/about_page_test.dart`, `test/services/policy_service_test.dart`

- [ ] **Step 1: Privacy text.** In both files replace the sentence that starts "If you installed the family build directly, the only time Bolo connects to the internet" with:

  > If you installed the family build directly, Bolo connects to the internet for two things only: to fetch the newest copy of this privacy text while a parent has this page open, and to download the AI model once if a parent turns on AI sentences. Nothing about your child is sent.

  Keep the sentence after it ("That way we can fix or update it...") as it is. The two files stay identical.

- [ ] **Step 2: Comments.** Reword "fully offline" in `app_channel.dart` and `main.dart` to "offline, except a parent-started AI model download". Add the model download to the INTERNET comment in the manifest.

- [ ] **Step 3: Gemma notice.** Add a Gemma section to `ATTRIBUTION.md` (model name, file, source repo, the notice line copied from the current terms at ai.google.dev/gemma/terms) and one line with the same notice to the About page. Add a test to `about_page_test.dart` that the About page shows the word `Gemma`.

- [ ] **Step 4: Run.** `flutter test --concurrency=1 test/features/about_page_test.dart test/services/policy_service_test.dart`. Expected: pass (fix any test that quoted the old sentence).

- [ ] **Step 5: Commit.** `git add -A && git commit -m "docs: privacy text and Gemma notice for the AI model download"`. Tell Adil A3 is due.

### Task 10: Device run and final check

- [ ] **Step 1: Full check.** `flutter analyze` clean. `flutter test --concurrency=1` green for the whole suite. `maestro test .maestro/sentence-fill-smoke.yaml` and `.maestro/core-board-smoke.yaml` on the Android phone AVD.

- [ ] **Step 2: Device run (needs A2 and A4).** On Adil's Android phone and iPhone: pick AI, download, run the ten seed sentences in English, Urdu and Arabic under Rules and under AI, write each AI answer and the seconds per sentence into the spec under the check table, then tap Remove and confirm the file is gone and the setting is Rules. If the model fails to load on the iPhone, add the increased-memory entitlements the plugin README names and note it.

- [ ] **Step 3: Whole-branch review**, then report to Adil with the numbers. No push and no merge until he says so.
