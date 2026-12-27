# Bolo whole sentences (fill-in of small words): design

Status: approved by Adil 2026-12-27.
Base: `feature/core-board` 8894a18 (not merged, not pushed). Work branch: `feature/sentence-fill-in`, cut from it.

## Context

The core board's sentence bar speaks exactly the tiles the child tapped, joined with spaces. I, want, go, park is spoken as "I want go park". The board has 205 words and almost none of the small joining words: a, the, is, am, are, to, and, my, me, it, have and will are all missing. Both home grids are full (phone 32 of 32, tablet 60 of 60), so they cannot simply be added as tiles.

Adil wants the child to be able to make whole sentences. The app should add the missing small words itself, with no extra taps.

This reopens two lines of the core-board spec of 2026-11-13: "Grammar is not fixed up" and the non-goal "keyboard or word prediction for the child". The first is replaced by this design. The second still stands.

## Decisions (Adil's)

1. **The app fills the words in.** The child taps the same tiles as today. The app works out the whole sentence and speaks it. No suggestion row, no extra taps.
2. **Two engines, both built, so they can be compared:**
   - **Rules:** hand-written rewrite rules on the device. They can add words, reorder words and change word forms, so Urdu gets whole sentences too.
   - **AI:** a small language model that runs on the device.
3. **A switch in parent settings** picks the engine. This is the A/B test: Adil flips the switch and compares.
4. **Nothing goes to a server.** An online AI rewrite was offered and turned down.
5. **AI stays, on newer phones only.** The on-device engine needs Android 11 or newer and a 64-bit phone. AI is offered there and on iPhones, and greyed out elsewhere. Bolo's Android minimum never goes up for this.
6. **A single build.** The feature, AI download included, works the same in the family build and the store build. No store-only split.

## What a local model can do today (tested 2026-12-27)

30 sentences made from the board's real tile labels were run through two Gemma 3 models on the Mac with llama.cpp. The script, the exact prompt and the raw results are in `tools/fill_spike/`. Scored by the assistant, not by a native speaker.

| Model | Size | English | Arabic | Urdu |
|---|---|---|---|---|
| Gemma 3 270M | about 300 MB | 3 of 10 | 2 of 10 | 0 of 10 |
| Gemma 3 1B | 584 MB in the phone format | 7 of 10 | 9 of 10 | 2 of 10 |

- The 270M model is not usable. It changed who is speaking ("I like play ball" became "You like play ball!") and what is being asked ("more water" became "Where is the water?").
- The 1B model is good in English and Arabic. Its English misses only left a word out ("I want to go toilet"). One Arabic miss changed the meaning ("more water" became "where is more water?").
- The 1B model is not usable in Urdu. It dropped tapped words (milk, apple, ball) and once answered with Telugu letters.
- French and Spanish were not tested. Speed on a phone was not tested. The test ran the GGUF file. A phone runs the `.litertlm` file, so phone results may differ a little.

So the AI engine is expected to be worth comparing in English and Arabic, and to lose in Urdu. That is why both engines are built.

## Design

### What the child sees

The sentence bar gets one new line of text under the tiles. It shows what Speak will say.

```
┌───────────────────────────────────────────────────────────────┐
│ [I] [want] [go] [park]                          ▶   ⌫   ✕   ⚙ │  tiles, as tapped (unchanged)
│ I want to go to the park                                      │  new line: what Speak will say
├───────────────────────────────────────────────────────────────┤
│ grid (unchanged)                                              │
```

- The tiles in the bar stay exactly as tapped, in tapped order. Delete last and Clear work on tiles as today. The line follows the tiles.
- The line is one row, right-to-left in Urdu and Arabic. If it is too long it scrolls sideways.
- Speak says the line as a single TTS utterance.
- When the setting is on, the bar is taller by the height of that line, all the time, even when the bar is empty. Nothing jumps while the child builds a sentence. When the setting is Off the bar is exactly as it is today.
- The grid, the tiles and every word position are untouched.

### The setting

Parent screen, core-board section, under Level and Child:

**Whole sentences:** Off, Rules, AI. Default: Rules.

- **Off:** today's behaviour. No line, bar at today's height, tiles joined with spaces.
- **Rules:** the rules engine below.
- **AI:** the on-device model below. Picking it the first time asks to download the model.

The choice is saved in `settings.json` (the `Settings` class), not in the board file. Reason: AI depends on a model file that exists only on this phone, so the choice must not travel in a `.bolo` backup. The board model stays at v4 and backups do not change.

### One seam

Both engines answer the same question: given the tapped words, the active language and the child's gender, what is the sentence? The board screen asks the engine picked in settings and shows the answer in the line. Speak speaks the line.

- Rules answer at once.
- AI answers late. Until its answer arrives the line shows the plain tapped words. When the answer arrives, and the tiles have not changed since, the line switches to it. Speak never waits: it says whatever the line shows at that moment.
- If an engine fails or has nothing to add, the line is the plain tapped words. The child always gets speech.
- **No TTS voice for the active language** (the existing check behind "voice not available"): speech stays as today, each word's own recording or clip in turn. The line still shows the whole sentence. This is expected for Urdu on iPhone (to confirm on a device).

### Rules engine

A pure function. Input: the tapped word ids, a rule set for the language, the child's gender. Output: the sentence text.

Rule sets are data: one JSON file per language under `assets/fill/` (`en.json`, `ur.json`). A language with no file passes through unchanged.

```json
{
  "version": 1,
  "sets": { "places": ["park", "shop", "zoo"], "an": ["apple", "egg"] },
  "rules": [
    { "match": ["i", "want", "go", "#places"], "say": "I want to go to the $4" },
    { "match": ["i", "want", "@action"], "say": "I want to $3" },
    { "match": ["i", "want", "@action", "@thing"], "say": "مجھے $4 $3 ہے" }
  ]
}
```

- A matcher is a word id (`want`), a word type (`@action`, the existing `WordType` names) or a named set of ids from the same file (`#places`).
- **A rule matches only when it covers the whole tapped sentence, first word to last.** The first rule in file order that matches wins. If none matches, the words are spoken as tapped.
- `say` is the whole sentence. `$n` is the label of the nth matched word in the active language and gender. `say` can also be `{"m": ..., "f": ...}`, picked by the child's gender, the same convention the labels use.

**Changed during the build (2026-12-27).** The first version let short rules fire anywhere in the sentence and chain (`take: 1`: "want to" then "go to the" then "park"). Two review rounds kept finding short rules firing next to words they did not expect: "mom not want water" came out as "mom do not want water", and in Urdu "I sad not want school" came out as "not sad, want school". Each fix added guard rules and brought new mistakes. With whole-sentence patterns every sentence the rules can say is one a pattern names in full, so it can be listed and checked. The cost: a sentence with no pattern is spoken as tapped, even if part of it could have been filled.

**What a pattern may do (decided during the build):**

- Add only small words: articles, "my", forms of be, do and have, "to", prepositions; in Urdu postpositions, helper verbs, case and agreement forms. It may swap a tapped verb only for the form Urdu grammar needs with that noun.
- Never add a verb or noun the child did not tap. "I want park" stays as tapped; it does not become "I want to go to the park".
- Never guess that a thing belongs to a person. Ownership is said only with the "mine" tile. Urdu اپنا only when the subject is "I".
- After a person word (mom, dad, teacher, friend), need and body words (hungry, thirsty, tired, scared, itchy, hot, cold, sick, hurt) and "all done" stay as tapped: "mom hungry" is as likely "Mom, I am hungry" as "mom is hungry".
- Never drop a tapped word or change its meaning. An honest gap beats a wrong sentence.

- A parent's photo word in a folder matches the type of its folder and uses its own label.
- No automatic capital letters or punctuation.

**Languages in this version: English and Urdu.** The builder drafts both rule sets, starting from the 20 seed sentences below and growing to at least 30 checked sentences per language. Adil checks every Urdu sentence before merge. Arabic, French and Spanish have no rule file yet and pass through unchanged under Rules.

### AI engine

> **Changed on 2026-12-28, after running the real engine.** Where this box and the text under it differ, the box wins.
>
> - **Model.** The 584 MB Gemma 3 1B file answers badly on this engine: 2 of 10 English test sentences, whatever the prompt. The 7 of 10 in the first test came from a different, larger copy (806 MB) that this engine cannot load. The app now uses **Qwen3 0.6B**: `Qwen3-0.6B.litertlm`, 613,722,264 bytes, SHA-256 `c5f39b4191926786c3e6668b62af4d6eb15248dfc7a5348252a9b406f33f2108`, Apache License 2.0, from `litert-community/Qwen3-0.6B` on Hugging Face. Gemma 4 E2B (2,482 MB, Apache 2.0) scores best in every language and is the upgrade if Adil wants the bigger download. Scores are in the appendix.
> - **Hosting.** The Qwen3 file needs no login, so the app downloads it straight from Hugging Face. The address is pinned to commit `8d42ab5f1db14cad987fac57aeb17d070f9e180d`. No GitHub release, no Gemma terms, no notice file. The About page and ATTRIBUTION.md name Qwen3 (Alibaba Cloud) and its Apache 2.0 licence.
> - **File check.** After the download the app checks the file's SHA-256 against the value above and only then makes it the active model. A file that does not match is deleted and the download counts as failed.
> - **Prompt.** The plugin sends everything staged for a turn as one user message. So the three examples are lines in the system instruction (`words -> sentence`) and the user message is `words ->`.
> - **Guard.** On top of the length rule, the answer is thrown away (plain words used) when it leaves out more than (tiles - 1) / 2 of the tapped words, rounded down, or leaves out a tapped "not" or "no". English "n't" counts as "not". The AI is asked only when two or more tiles are tapped.
> - **Storage.** The engine writes a cache file about as large as the model beside the app's files (602 MB for Qwen3 0.6B on the CPU), so AI uses about 1.2 GB of disk. Remove deletes the cache too. The cache is kept out of Android phone backup.
> - **Phones that cannot run AI.** If the saved setting is AI on such a phone (for example after a restore), the app behaves as Rules and never calls the engine.
> - **Privacy text.** It names huggingface.co as the place the model comes from.

**Plugin.** `flutter_edge_ai` with the `flutter_edge_ai_litertlm` engine (pub.dev, publisher sashadenisov.dev). This is the renamed `flutter_gemma`, whose last release says it is frozen and points here. Facts read from the packages on 2026-12-27:

- iOS minimum 15.0, the same as Bolo. iOS needs `use_frameworks! :linkage => :static` in the Podfile (Bolo has plain `use_frameworks!`), and large models may need the increased-memory entitlements.
- The LiteRT engine needs Android `minSdk 30` and is `arm64-v8a` only. Its build step skips 32-bit and does not fail.
- The newest core needs Flutter 3.47. Bolo and its CI are on Flutter 3.44.2, where pub resolves core 2.9.0 with engine 1.24.0 or newer. No Flutter upgrade is part of this work.

**Bolo's Android minimum stays where it is.** The plugin's higher minimum is overridden in the manifest, and the AI code is only ever called on Android 11+ arm64. Elsewhere the AI choice is greyed out with a short note. On iPhone it is offered on iOS 15 and up.

**Model.** Gemma 3 1B, instruction-tuned, 4-bit: `Gemma3-1B-IT_multi-prefill-seq_q4_ekv4096.litertlm`, 584 MB, from `litert-community/Gemma3-1B-IT` on Hugging Face.

**Hosting.** Google's copy answers 401 without a login, so the app cannot download it from there. Bolo hosts its own copy:

1. Adil signs in to Hugging Face, accepts the Gemma terms and downloads the file.
2. Adil attaches it to a GitHub release on the public Bolo repo (or OKs the upload at that time).
3. The app downloads from that release URL, pinned to the release tag.

The Gemma terms allow passing the model on if recipients get a copy of the terms, the use restrictions are kept in Bolo's own terms, and a notice file ships with it. Adil reads the current terms when he accepts them. The notice goes in ATTRIBUTION.md and the About page. If Adil decides against hosting it, the AI half stops there and Rules ships alone.

**Download, not bundled.** The app does not grow by the size of the model. When the parent picks AI the first time, the app asks "Download the AI model? About 600 MB. Wi-Fi recommended.", shows progress, and switches to AI only when the download finishes. If it fails or is cancelled, the setting stays where it was. After that it works offline. A "Remove AI model" action next to the setting deletes the file and puts the setting back to Rules.

**Privacy text.** The family build's privacy page says the app only uses the internet to fetch that page. It gets one new sentence: a parent can choose to download the AI model, and nothing about the child is sent. Three copies change: `assets/legal/privacy.txt`, `docs/legal/privacy.txt`, and the hosted copy, which Adil updates by hand. The "fully offline" comment in `lib/services/app_channel.dart` is reworded to match.

**Prompt.** The exact one from the test (appendix). The instruction is in English and names the target language. Three examples per language. The child's gender is not passed to the model. Temperature 0, top-k 1, a small output cap. All five languages are allowed. The builder writes the French and Spanish examples on the same three shapes, and they stay marked as untested.

**When it runs.** Each time the tapped tiles change, after a short pause. Only the latest request counts. Answers for tiles that have since changed are thrown away.

**Guard.** The answer is cut to its first line. It is thrown away (plain words used) if it is empty or longer than twice the number of tiles plus six words.

**Never loaded at app start.** The model loads the first time it is needed, so the board always opens.

**Crash-loop guard.** Before loading the model the app writes a marker to `settings.json`, and clears it after the load succeeds. If the marker is still there at the next start, the last load killed the app (most likely out of memory). The app then sets Whole sentences back to Rules and shows a note in parent settings. A child must never be left with a board that dies on every tap. There is no check of the phone's memory size in this version.

### Order of work, and the check that gates the AI half

The rules half is built first and does not depend on anything below.

Before any AI code, a throwaway check of the plugin answers these. Each has a rule:

| Check | How | Rule | Result (2026-12-27) |
|---|---|---|---|
| The app with the plugin still starts and runs the board on old Android | Android 9 (API 28) emulator | Fails: AI half is dropped. Report. | Pass, on an API 24 arm64 emulator (lower than the planned 28). The app starts and the board works. `core-board-smoke.yaml` did not go fully green: its last line (`assertNotVisible: "want"`) fails because "want" is also a home tile, and two other runs, one without the plugin, lost the Delete tap. Checked again the same night on a second API 24 emulator with the plugin build: of three runs with only that last line replaced, two lost the Delete tap and one passed every step; twelve direct taps (`adb shell input tap`) on a tile and on Delete all worked. Read as a pass: the lost tap is Maestro on this emulator, not the plugin and not the app. The rule says a failing flow drops the AI half, so this reading is for Adil to accept; Task 10 repeats the run with the flow's last line fixed. |
| 32-bit Android still builds and holds every other plugin's code | Inspect the release APK. A real 32-bit phone if Adil has one. | Fails: AI half is dropped. Report. | Pass. The fat APK has `libflutter.so` and `libapp.so` under `armeabi-v7a`; the plugin's `libLiteRtLm.so` and `libStreamProxy.so` are under `arm64-v8a` only. No real 32-bit phone tried. |
| Pub resolves on Flutter 3.44.2 without an upgrade | `flutter pub get`, analyze, tests | Needs a Flutter upgrade: stop and ask Adil. | Pass. `flutter_edge_ai` 2.9.0 and `flutter_edge_ai_litertlm` 1.24.0; `flutter analyze` clean; `ai_support_test.dart` passes (full suite not run here). `minSdk` stays 24, with no manifest override needed. |
| iOS still builds with static pod linkage | iPhone 17 simulator build | Fails: stop and ask Adil. | Pass. Debug simulator build (iPhone 17) succeeded with `:linkage => :static`. |
| Size the plugin adds | Compare release APK and IPA sizes | Arm64 APK grows by more than 30 MB: stop and ask Adil. | Pass. Arm64 APK 21,313,940 to 43,750,186 bytes (+22.4 MB). armv7 +1.1 MB, x86_64 +1.1 MB. IPA not measured. The plugin also adds the `FOREGROUND_SERVICE` and `RECEIVE_BOOT_COMPLETED` permissions. |
| Time per sentence, and whether the model loads | Adil's real Android phone and iPhone, with the model file | No stop rule. The numbers go in the comparison. | Not run. |

The last row and all manual AI testing wait for Adil's hosting steps above. Nothing else does.

**Run again on 2026-12-28 (emulators and a simulator, no real phone):**

| Check | Device | Result |
|---|---|---|
| Both Maestro flows | Android 16 (API 36) emulator | `sentence-fill-smoke.yaml` 16 of 16 steps, `core-board-smoke.yaml` 20 of 20 steps. Its last step now checks the sentence line. |
| Both Maestro flows on old Android | Android 7 (API 24) emulator | `sentence-fill-smoke.yaml` green 2 runs of 2. `core-board-smoke.yaml` green 1 run of 3; the other two lost the Delete tap, the same as on 12-27 and as without the plugin. Still Adil's reading to accept. |
| AI on a phone that cannot run it | Android 7 (API 24) emulator | AI is greyed with "AI needs a newer phone." A setting saved as AI runs as Rules with no engine or download activity. |
| Download, file check, answers, Remove, Cancel | Android 16 emulator and iPhone 17 simulator | All work with the real 614 MB download from Hugging Face. The download took 60 to 136 s on this link. |
| Time per sentence | Android 16 emulator (CPU), iPhone 17 simulator (GPU) | Emulator 2.7 to 3.0 s from the last tap to the sentence, simulator within 3 to 4 s. Both include the 0.4 s pause. The first sentence after a start also loads the model (about 2 s more on the emulator). Real phones: not run. |
| App memory with the model loaded | Android 16 emulator | 1.98 GB. |
| Slow link on Android | Android 16 emulator, slowed network | An attempt stops at 9 minutes and starts again from zero. After two attempts (about 18 minutes) the download fails for good. |
| Phone backup with the model and its cache on the phone | Android 16 emulator (release-style build), iPhone 17 simulator | Android: the backup succeeds at 0.15 MB, with the model and the cache left out. iPhone: the model folder and both cache files carry the do-not-back-up flag. |

### The A/B test

Manual. Adil switches between Off, Rules and AI on the same phone and compares the line and the speech. No automatic split of users, no new analytics events. The closed nine-event list and its CI guard are not touched.

## Seed sentences (first golden tests)

Tile labels exactly as on the board. Adil: the Urdu column is yours to correct.

| Tiles (English) | Sentence | Tiles (Urdu) | Sentence |
|---|---|---|---|
| I want go park | I want to go to the park | میں چاہیے جانا پارک | مجھے پارک جانا ہے |
| I hungry | I am hungry | میں بھوک لگی ہے | مجھے بھوک لگی ہے |
| where mom | where is mom | کہاں امی | امی کہاں ہیں |
| I not want milk | I do not want milk | میں نہیں چاہیے دودھ | مجھے دودھ نہیں چاہیے |
| open bottle | open the bottle | کھولو بوتل | بوتل کھولو |
| I want eat apple | I want to eat an apple | میں چاہیے کھانا سیب | مجھے سیب کھانا ہے |
| I like play ball | I like to play ball | میں پسند کھیلنا گیند | مجھے گیند کھیلنا پسند ہے |
| more water | more water | اور پانی | اور پانی |
| he tired | he is tired | وہ تھکن ہو رہی ہے | اسے تھکن ہو رہی ہے |
| I want go toilet | I want to go to the toilet | میں چاہیے جانا ٹوائلٹ | مجھے ٹوائلٹ جانا ہے |

## Approaches considered

1. **Add-only rules.** A list per language that only adds words between tapped words. Smallest build, no size cost, never changes a tapped word. Cannot do Urdu, which needs a different word order and different word forms. Not picked on its own: its job is covered by rewrite rules.
2. **Rewrite rules (picked).** Rules that can add, reorder and change forms. The only on-device way to get Urdu that is known to work. About twice the work of add-only, and each language's rules need a native check.
3. **Local AI model (picked, as the second engine).** Good English and Arabic in the test, poor Urdu, a 584 MB download, newer phones only, can drop or change a tapped word. Picked so it can be compared with rules on real phones.
4. **Online AI rewrite.** Best sentences in every language. Needs internet and a server, sends a child's words off the phone, adds a wait before speech, costs money per use. Turned down by Adil.
5. **The phone's built-in model** (Gemini Nano, Apple's model). Only on newer high-end phones. Apple's language list has no Arabic or Urdu. Dropped.
6. **Suggest the next word.** A row of likely next words the child taps. Offered and not picked: every filler costs a tap and the row changes on its own.
7. **The llama.cpp engine of the same plugin.** Runs the exact file that was tested, and that file needs no login. But it needs iOS 16.4, it is 806 MB, and it runs on the CPU only. Not picked. It is not a fallback either: if the LiteRT engine fails its check, the AI half is dropped.

## Calls made by the assistant (Adil to check)

1. The whole sentence shows as **one line of text under the tiles in every language**, not as grey words between the tiles. The first sketch shown to Adil had grey words between tiles. Rewrite rules reorder words and the AI returns free text, so neither can be drawn between tiles.
2. **Off is a third choice**, as a baseline for the comparison and for parents or therapists who do not want words added.
3. **Default is Rules.**
4. The setting lives in `settings.json`, so it is per phone and not in backups.
5. The model is **downloaded when AI is picked**, from a Bolo GitHub release, with a Remove action.
6. The AI runs as the child builds the sentence, and Speak never waits for it.
7. Rules ship for **English and Urdu only** in this version.
8. Work goes on a **new branch on top of `feature/core-board`**, so the core board can still be merged on its own without the plugin and the model.
9. "A/B testing" is read as a manual switch, with no analytics.
10. "A single build" is read as: the feature is the same in the family and store builds. It is not read as merging those two builds into one.
11. The plugin is `flutter_edge_ai`, not the frozen `flutter_gemma`, with no Flutter upgrade.
12. The stop rules in the check table, including the 30 MB size limit.
13. The AI prompt is kept exactly as tested. Gender is not passed to it.

## Non-goals

- New filler tiles on the board.
- A suggestion row, a keyboard or word prediction for the child.
- Rule files for Arabic, French and Spanish.
- Training or fine-tuning a model.
- A screen that shows Rules and AI side by side.
- Any change to the Simple board, type-to-speak, the board file or backups.
- New analytics events.
- Larger models (2 GB and up). Not tested, and too big for the phones Bolo is aimed at.
- A Flutter upgrade, an iOS minimum change, or a second AI engine.
- Merging the family and store builds.

## Anti-goals (fail even if it works)

- Anything the child typed or tapped leaves the phone.
- Speak is slower than today, or silent, in any setting.
- A tile moves, or the bar changes height while the child is using it.
- The board fails to open, or dies on a tap, on a phone it runs on today.
- Bolo's Android minimum goes up.
- New animations or sounds on the child's screen.
- The app download grows by the size of the model.

## Reuse (existing code)

- Sentence state: `lib/features/core_board/sentence.dart` (unchanged, tiles stay the source of truth)
- Bar: `lib/features/core_board/sentence_bar.dart` (add the line and the taller height)
- Board screen wiring and Speak: `lib/features/core_board/core_board_screen.dart`
- Speech: `SpeechService.speakSentence` in `lib/services/speech_service.dart` (accept the sentence text, keep the no-voice path)
- Word types, labels with gender forms: `lib/models/core_vocab.dart`
- Settings and its notifier: `lib/services/settings_store.dart`
- Parent core section: `lib/features/parent/parent_screen.dart` (the `SegmentedButton` pattern used for Level and Child)
- "Latest request wins" counter: the `_generation` pattern in `speech_service.dart`
- Privacy text and its fetch: `assets/legal/privacy.txt`, `docs/legal/privacy.txt`, `lib/services/policy_service.dart`
- Test fakes: `test/support/fakes.dart`
- `android.permission.INTERNET` is already in the main manifest.

## Verification

- `flutter analyze` clean. `flutter test --concurrency=1` green: the 205 on the base plus new ones:
  - engine: whole-sentence match, first match wins, `$n`, gender forms, sets, types, photo words, pass-through with no rule file;
  - golden sentences: at least 30 per language for English and Urdu, including the seed table;
  - guard: every word id, type and set named in a rule file exists in `core_board.json`;
  - bar: the line shows, follows delete and clear, and the bar height does not change as tiles are added;
  - settings: the new field loads with its default from an old `settings.json`, and the crash marker flips the setting back to Rules;
  - AI seam with a fake model: late answer replaces the line, stale answer is dropped, a failing model gives plain words, the guard rejects a long answer.
- Maestro `.maestro/sentence-fill-smoke.yaml`: on the core board tap I, want, go, park and see "I want to go to the park". Android phone AVD in landscape. On iOS use point taps (text taps land wrong in landscape).
- The check table above, with its results written into this document.
- Manual on Adil's real Android phone and iPhone: download the model, run the seed sentences in English, Urdu and Arabic under Rules and AI, note the time per sentence, remove the model. The rules half is also run on the iPhone 17 simulator, never iOS 18.
- Manual in Urdu: right-to-left line, female forms when the child is a girl.

## Left to the builder

- Names of classes, files and providers.
- Font size and exact height of the new line, and how it scrolls.
- The length of the pause before the AI runs.
- The wording of the parent texts and the privacy sentence, kept as short as the ones there now.
- How the rule sets are loaded and cached.
- The rules themselves beyond the seed table.
- The exact plugin versions that resolve on Flutter 3.44.2.

## Appendix: the AI prompt as tested

System instruction, with the language name filled in (English, Urdu, Arabic, French, Spanish):

> A child taps picture-board words. Turn the words into one short, natural sentence in {lang}. Keep every word's meaning. Add only small grammar words. Do not add new ideas. Reply with the sentence only.

Then three example turns per language, then the tapped words as the user turn.

Note, 2026-12-28: the plugin sends everything staged for a turn as one user message. So in the app the three examples are lines in the system instruction (`words -> sentence`) and the user message is `words ->`. The earlier scores were measured with real example turns. They have to be measured again on a device.

| Language | Words | Answer |
|---|---|---|
| English | I want drink juice | I want to drink juice. |
| English | you happy | You are happy. |
| English | where ball | Where is the ball? |
| Urdu | میں چاہیے پانی | مجھے پانی چاہیے۔ |
| Urdu | آپ خوش | آپ خوش ہیں۔ |
| Urdu | کہاں گیند | گیند کہاں ہے؟ |
| Arabic | أنا أريد شرب عصير | أنا أريد أن أشرب عصيرًا. |
| Arabic | أنت سعيد | أنت سعيد. |
| Arabic | أين كرة | أين الكرة؟ |

The 30 test sentences and both models' answers are in `tools/fill_spike/out-270m.txt` and `tools/fill_spike/out-1b.txt`. `tools/fill_spike/test.py` reruns them against a local `llama-server`.

### Measured again on the real engine (2026-12-28)

The first test ran a different copy of the model on a different engine, so its scores did not carry over. These scores come from the engine the app ships, with the prompt shape the app sends, on the same 30 sentences plus 10 French and 10 Spanish ones. Each cell is: exact answers / other answers shown / thrown away by the guard, out of 10.

| Model | Download | English | Urdu | Arabic | French | Spanish |
|---|---|---|---|---|---|---|
| Gemma 3 1B 4-bit (first choice, dropped) | 584 MB | 0/6/4 | 0/7/3 | 2/4/4 | not run | not run |
| **Qwen3 0.6B (chosen)** | 614 MB | 7/3/0 | 1/1/8 | 6/2/2 | 2/2/6 | 5/3/2 |
| Qwen3 1.7B 4-bit | 977 MB | 5/3/2 | 0/10/0 | 4/6/0 | not run | not run |
| Gemma 4 E2B | 2,482 MB | 9/1/0 | 3/6/1 | 6/2/2 | 7/1/2 | 8/1/1 |

Urdu from the small model is mostly thrown away by the guard, so an Urdu child on AI mostly sees plain words. The Urdu rules are the better choice there. All answers are in `tools/fill_spike/out-litert.txt`. `tools/fill_spike/litert_bench.dart` reruns the test and says how at its top.
