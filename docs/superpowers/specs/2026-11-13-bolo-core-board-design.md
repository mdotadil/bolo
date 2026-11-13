# Bolo core-word board (ages 6-12, landscape): design

Status: approved by Adil 2026-11-13. Base: main e971837 (v3.0.0 + natural voice).
At time of writing: v3 is merged and tagged; the bundled-clip step and `tools/split_voice_clips.py` (freevoicereader.com) are on main with empty clip folders.

## Context

Bolo today is a tap-to-speak board for a nonverbal child aged 3-7 (in practice it fits about 3-5): 31 picture cards in 5 categories, one tap speaks one word, portrait only, no sentence strip. Adil wants Bolo to also serve **older nonverbal kids (6-12)** with an AAC-device-style **landscape** board.

The scan of github.com/autistic-wiring/aac-system was done for ideas. It is a small React toddler app copied from GoTalk NOW, has **no license**, and ships ripped GoTalk, LessonPix and ARASAAC (non-commercial) art. Nothing from it is copied. Ideas only: a message bar, blank slots that hold places, guarding against ghost taps after a page change.

There is no test child. The design follows how real AAC devices work: core words on the home page, words that never move (motor planning), a sentence bar, colour by word type, topic folders, and a grid that grows without moving words. The target market is Pakistan and MENA, where Urdu and Arabic AAC barely exists. Bolo's five languages and family voice recordings are its edge.

## Decisions (Adil's)

1. **A second board.** Today's board stays exactly as it is. A new "core words" board is added and chosen in parent mode.
2. **Ages 6-12.** No test child: build for the market, find testers later.
3. **Phones and tablets.** The layout adapts per device: each device class has its own fixed spots.
4. **v3 merged to main first** (done: tag v3.0.0). The new work branches off main.
5. **Small words with no Mulberry picture** (you, he, she, we, they, that, not, yes, all, here, there, again…) show as **a word on its colour**, with no picture.
6. **The parent sets the child's gender.** Words with gendered forms in ur/ar/fr/es use the matching form.
7. **All five languages at launch** (en, ur, ar, fr, es).
8. **Free for everyone.** Not part of the supporter unlock.
9. **Don't wait for voice clips.** The core board works with recording, then phone TTS. Bundled clips slot into `speakCard` whenever they exist.
10. **Voice clips come from freevoicereader.com** (replaces ElevenLabs). Risk noted and accepted: its terms don't grant commercial rights to the audio and leave voice-model limits to the user. Mitigation: never use Microsoft Edge voices; prefer Kokoro (open Apache-2.0 model) where it has the language, and Google voices for ur/ar; record which voice was used per language in ATTRIBUTION.md.
11. **No voice for the language: "speak all" plays each word in turn** (each word's own recording or clip or fallback, with a short gap), same as tapping them one by one.

## Design

**Board choice.** Parent mode gets a "Board" setting: Simple (today's board) or Core words. Existing installs stay on Simple. Simple runs portrait. Core words runs landscape (left and right).

**Grid size.** It is picked once from `MediaQuery.size.shortestSide` (600 or more = tablet), never from width, so it cannot change at runtime.
- Tablet: 10 × 6 = 60 spots.
- Phone: 8 × 4 = 32 spots.
- The sentence bar sits above the grid.

**Fixed positions.** Every word and every folder button has a fixed (row, col) for each grid size, stored in the vocabulary data. Nothing can move a word: hiding a word, the level, rotation, split screen. A hidden word or a word above the current level shows as an **empty slot of the same size** that can't be tapped.

**Levels.** The grid grows in 3 levels set by the parent. Each word **and each folder button** has a level, and higher levels fill spots that were empty. Folder buttons count toward the spots.
- Tablet: about 24, then 40, then 60 spots.
- Phone: about 16, then 24, then 32 spots (phone level 1 ≈ 12 core words + 4 folders).
- Core words that don't fit on the phone home go into a phone-only "More words" folder.

**Colour by word type.** A muted version of the usual scheme, so it keeps the current sensory rules:
- people and pronouns: yellow
- actions: green
- describing words: blue
- things: orange
- social, yes and no: pink
- questions: purple
- little words: grey

Text contrast must meet WCAG AA.

**Folders.** Food, drinks, places, people, school, feelings, body, play and time (about 9). Each is a page on the same grid, with a "home" button in a fixed spot. After the child taps a word in a folder, the board goes back to home. For about 300 ms after a page change, taps are ignored, so the finger that opened the folder doesn't press a word on the new page.

**Sentence bar.** Each tap speaks the word right away and adds it, picture and label, to the bar.
- Controls: speak all (tapping the bar does the same), delete last, clear.
- Up to about 12 words. The bar scrolls.
- Right-to-left in ur and ar.

**Speech.**
- Tapping a word uses the existing `speakCard` chain (parent recording, then bundled clip, then TTS).
- Speaking the whole sentence is a **single TTS utterance of the joined labels** in the active language. Stitching clips together sounds choppy and mixes voices.
- **If the phone has no TTS voice for the active language**, speak all plays each word's own `speakCard` in order with a short gap. Reuse the check behind parent mode's "voice not available" note.
- Telegraphic sentences ("I want go park") are normal in AAC. Grammar is not fixed up.

**Languages and gender.**
- Each word has labels in all 5 languages. A label can be a string or `{"m": ..., "f": ...}`, chosen by the child's gender.
- The gender setting is asked when the parent first switches to Core words, and can be changed later.
- Gender means **the child's own gender only**. Forms that depend on the listener (Arabic "you" said to a girl) or on someone else being described wait for a later version.
- In ur and ar the grid is mirrored. Switching language is the one accepted case where words move.

**Symbols.** About 150 to 200 more Mulberry SVGs are added (source: github.com/mulberrysymbols/mulberry-symbols; the symbol list is `scripts/data/symbol-info-en.csv`). They must pass `test/guards/svg_no_css_test.dart` (`tool/inline_svg_styles.py` exists for that). Words with no picture use word-on-colour. ATTRIBUTION.md is updated (CC-BY-SA).

**Vocabulary (about 200 words).**
- About 50 core words on home, plus folder words.
- Built from published research lists of core words for school-age kids.
- **Must not copy a commercial app's layout** (LAMP WFL, TD Snap Core First, Proloquo2Go Crescendo): legal risk, and the house rule.
- The builder drafts the translations. Adil checks the Urdu. Arabic, French and Spanish each need a native speaker check before the store release (release gate).

**Parent tools on the core board.**
- Hide a word: its slot goes blank.
- Record a word.
- Set the level and the child's gender.
- Add photo words **into empty spots in folders only** (for example the people folder: names, school). The home core grid is never edited by parents.

**Data.**
- New asset `assets/board/core_board.json`: words (id, type, level, labels with optional gender forms, symbol or none) plus a layout per grid size (positions for home and each folder). `tools/split_voice_clips.py` already reads a top-level `words` list from this file for voice lists.
- Board model **v4** adds: `boardStyle` (simple | core), `childGender`, `coreLevel`, and core-board state (hidden ids, custom folder words).
- **Shared across boards by word id.** A word on both boards (eat, more, help) uses the **same id**, so its recordings and tap counts carry over. Hidden state and photo cards stay per board. The insights label lookup must also search core-board words.
- Migration v3 → v4: everyone gets `simple`, and existing data is kept.
- The `.bolo` backup carries the new fields. A v3 app already rejects newer backups.

**Simple-board fix.** A hidden card on today's board currently shifts the cards after it (`lib/features/board/board_screen.dart:25-26`). It becomes an empty slot instead. This is visible for the current child: blank holes appear where hidden cards were.

**Voice clips.** `tools/split_voice_clips.py` (on main) writes per-language word lists, and splits each downloaded MP3 on silence into `assets/voice/<lang>/<id>.mp3` and `<id>.f.mp3` for female forms. Remaining for this feature: `speakCard` picks `<id>.f.mp3` when the child is a girl and the file exists, otherwise `<id>.mp3`. Clip generation itself happens after the vocabulary is final (Adil on the site, see `tools/VOICE_SETUP.md`).

**Analytics and insights.** Core-board taps count in the existing `UsageStore` by word id. No new analytics events, because the CI guard keeps the 9-event list closed.

### Non-goals (v1)
- grammar buttons (eat → ate)
- keyboard or word prediction for the child
- eye-gaze or switch access
- multiple child profiles
- restore last message
- kiosk mode
- keyguard sizing
- syncing positions between phone and tablet
- a sentence bar on the Simple board
- word forms that depend on the listener's gender

### Anti-goals (fail even if it works)
- A word changes spot for any reason other than a language switch.
- Copied commercial layouts or non-commercial art.
- New animations or sounds beyond the existing sensory rules.
- A babyish look: it must suit a 12-year-old. Mulberry is adult-styled, which helps.

## Reuse (existing code)

- `SpeechService.speakCard` / `speakText`: `lib/services/speech_service.dart`
- `BoardNotifier.speakAndCount`, providers: `lib/features/board/board_providers.dart`
- `CardTile`: `lib/features/board/card_tile.dart` (add a type colour and a text-only variant)
- Grown-up gate: `hold_to_open.dart`
- Parent screen sections: `parent_screen.dart` (add Board, Level, Gender)
- `BoardStore` atomic writes, corrupt-file fallback, migration chain: `lib/services/board_store.dart`
- `backup_service.dart`: staging restore, zip-slip guard, photo re-pointing
- Record and add-card sheets
- `UsageStore`
- Test fakes: `test/support/fakes.dart`
- Orientation: `lib/main.dart:22` (becomes per-board), and `ios/Runner/Info.plist` (allow landscape on iPhone)

## Verification

- `flutter analyze` clean; `flutter test --concurrency=1` green (127 baseline + new):
  - layout: no two items share a spot, every level is a subset of the next, every folder has its home button;
  - asset: every word has all 5 labels, gender forms where needed, symbol files exist;
  - migration v3 → v4 and a backup round trip;
  - sentence bar logic;
  - **hiding a word or changing the level changes no other word's position**, on both boards.
- Maestro `.maestro/core-board-smoke.yaml` on an Android phone AVD in landscape plus one Android tablet AVD.
- iOS: iPhone 17 simulator plus one iPad. Never iOS 18.
- Manual pass in Urdu and Arabic: mirrored grid, right-to-left sentence bar, female forms when gender is girl.
- Simple board: a v3 → v4 upgrade keeps the child's board; hidden cards now leave blank slots.
