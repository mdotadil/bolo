import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SentenceFill { off, rules, ai }

/// Parent-scoped app settings. Deliberately a SEPARATE file from board.json:
/// 1. Backups (.bolo) zip board.json + media and must NOT carry consent or
///    entitlement onto another phone (a restore must not flip that phone's
///    privacy choice or grant a purchase that wasn't made there) — so
///    settings.json is excluded from BackupService on purpose.
/// 2. board.json's corrupt-reset path rebuilds the board from defaults; that
///    path must never silently reset a parent's telemetry opt-out.
class Settings {
  final bool telemetryEnabled; // store channel: diagnostics consent
  final bool supporterUnlocked; // store channel: one-time IAP entitlement
  final SentenceFill sentenceFill;
  final bool aiLoading; // set while the model loads; still set = it killed us
  final bool aiFellBack; // note for the parent after that
  final bool aiModelMissing; // note: AI was on, its model not on this phone

  const Settings({
    this.telemetryEnabled = true,
    this.supporterUnlocked = false,
    this.sentenceFill = SentenceFill.rules,
    this.aiLoading = false,
    this.aiFellBack = false,
    this.aiModelMissing = false,
  });

  Settings copyWith({
    bool? telemetryEnabled,
    bool? supporterUnlocked,
    SentenceFill? sentenceFill,
    bool? aiLoading,
    bool? aiFellBack,
    bool? aiModelMissing,
  }) =>
      Settings(
        telemetryEnabled: telemetryEnabled ?? this.telemetryEnabled,
        supporterUnlocked: supporterUnlocked ?? this.supporterUnlocked,
        sentenceFill: sentenceFill ?? this.sentenceFill,
        aiLoading: aiLoading ?? this.aiLoading,
        aiFellBack: aiFellBack ?? this.aiFellBack,
        aiModelMissing: aiModelMissing ?? this.aiModelMissing,
      );

  factory Settings.fromJson(Map<String, dynamic> json) => Settings(
        telemetryEnabled: json['telemetryEnabled'] as bool? ?? true,
        supporterUnlocked: json['supporterUnlocked'] as bool? ?? false,
        sentenceFill: SentenceFill.values.asNameMap()[json['sentenceFill']] ??
            SentenceFill.rules,
        aiLoading: json['aiLoading'] as bool? ?? false,
        aiFellBack: json['aiFellBack'] as bool? ?? false,
        aiModelMissing: json['aiModelMissing'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'telemetryEnabled': telemetryEnabled,
        'supporterUnlocked': supporterUnlocked,
        'sentenceFill': sentenceFill.name,
        'aiLoading': aiLoading,
        'aiFellBack': aiFellBack,
        'aiModelMissing': aiModelMissing,
      };
}

/// aiLoading true means the last model load killed the app: AI goes back to
/// rules, with a note. A parent's Off or Rules stays.
Settings recoverFromAiCrash(Settings s) {
  if (!s.aiLoading) return s;
  final wasAi = s.sentenceFill == SentenceFill.ai;
  return s.copyWith(
    sentenceFill: wasAi ? SentenceFill.rules : null,
    aiLoading: false,
    aiFellBack: wasAi ? true : null,
  );
}

/// settings.json store with BoardStore's exact durability pattern:
/// tmp+rename atomic writes; corrupt file set aside as .corrupt + defaults.
class SettingsStore {
  SettingsStore(this._dir);
  final Directory _dir;

  File get _file => File('${_dir.path}/settings.json');

  /// Last loaded or saved settings; null before the first of either.
  Settings? get current => _current;
  Settings? _current;

  Future<Settings> load() async {
    if (_file.existsSync()) {
      try {
        return _current = Settings.fromJson(
            jsonDecode(await _file.readAsString()) as Map<String, dynamic>);
      } catch (_) {
        // Keep the broken file for diagnosis, fall back to defaults.
        try {
          _file.renameSync('${_file.path}.corrupt');
        } catch (_) {}
      }
    }
    return _current = const Settings();
  }

  Settings? _unsaved;
  Future<void>? _saving;

  /// One write at a time: two at once would mix their texts in the tmp file.
  /// Ends when the newest settings are written.
  Future<void> save(Settings settings) {
    _current = _unsaved = settings;
    return _saving ??= _saveAll();
  }

  Future<void> _saveAll() async {
    while (_unsaved != null) {
      final next = _unsaved!;
      _unsaved = null;
      await _write(next);
    }
    _saving = null;
  }

  Future<void> _write(Settings settings) async {
    try {
      final tmp = File('${_file.path}.tmp');
      await tmp.writeAsString(jsonEncode(settings.toJson()), flush: true);
      tmp.renameSync(_file.path);
    } catch (_) {
      // Persistence must never take down the app; in-memory settings stand.
    }
  }
}

final settingsStoreProvider = Provider<SettingsStore>(
    (ref) => throw UnimplementedError('override in main'));

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

class SettingsNotifier extends AsyncNotifier<Settings> {
  @override
  FutureOr<Settings> build() {
    // main() has already loaded them: no loading frame on the child's board.
    final store = ref.read(settingsStoreProvider);
    return store.current ?? store.load();
  }

  Settings get _settings => state.value ?? const Settings();

  Future<void> _update(Settings next) async {
    state = AsyncData(next);
    await ref.read(settingsStoreProvider).save(next);
  }

  Future<void> setTelemetryEnabled(bool enabled) =>
      _update(_settings.copyWith(telemetryEnabled: enabled));

  Future<void> setSupporterUnlocked(bool unlocked) =>
      _update(_settings.copyWith(supporterUnlocked: unlocked));

  Future<void> setSentenceFill(SentenceFill value) =>
      _update(_settings.copyWith(sentenceFill: value));

  Future<void> setAiLoading(bool v) => _update(_settings.copyWith(aiLoading: v));

  Future<void> clearAiFellBack() =>
      _update(_settings.copyWith(aiFellBack: false));

  /// AI is on and its model is not on this phone: Rules, with a note.
  Future<void> setAiModelMissing() => _update(_settings.copyWith(
      sentenceFill: SentenceFill.rules, aiModelMissing: true));

  Future<void> clearAiModelMissing() =>
      _update(_settings.copyWith(aiModelMissing: false));
}
