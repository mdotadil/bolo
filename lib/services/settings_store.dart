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

  const Settings({
    this.telemetryEnabled = true,
    this.supporterUnlocked = false,
    this.sentenceFill = SentenceFill.rules,
  });

  Settings copyWith({
    bool? telemetryEnabled,
    bool? supporterUnlocked,
    SentenceFill? sentenceFill,
  }) =>
      Settings(
        telemetryEnabled: telemetryEnabled ?? this.telemetryEnabled,
        supporterUnlocked: supporterUnlocked ?? this.supporterUnlocked,
        sentenceFill: sentenceFill ?? this.sentenceFill,
      );

  factory Settings.fromJson(Map<String, dynamic> json) => Settings(
        telemetryEnabled: json['telemetryEnabled'] as bool? ?? true,
        supporterUnlocked: json['supporterUnlocked'] as bool? ?? false,
        sentenceFill: SentenceFill.values.asNameMap()[json['sentenceFill']] ??
            SentenceFill.rules,
      );

  Map<String, dynamic> toJson() => {
        'telemetryEnabled': telemetryEnabled,
        'supporterUnlocked': supporterUnlocked,
        'sentenceFill': sentenceFill.name,
      };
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

  Future<void> save(Settings settings) async {
    _current = settings;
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
}
