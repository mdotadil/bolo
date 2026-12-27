import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/services/settings_store.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('bolo_settings'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('defaults when no file exists: telemetry on, supporter locked',
      () async {
    final s = await SettingsStore(tmp).load();
    expect(s.telemetryEnabled, isTrue);
    expect(s.supporterUnlocked, isFalse);
  });

  test('save/load round-trips both fields atomically', () async {
    final store = SettingsStore(tmp);
    await store.save(
        const Settings(telemetryEnabled: false, supporterUnlocked: true));
    final s = await store.load();
    expect(s.telemetryEnabled, isFalse);
    expect(s.supporterUnlocked, isTrue);
    expect(File('${tmp.path}/settings.json.tmp').existsSync(), isFalse);
  });

  test('missing keys fall back to defaults (forward compatibility)',
      () async {
    File('${tmp.path}/settings.json').writeAsStringSync('{}');
    final s = await SettingsStore(tmp).load();
    expect(s.telemetryEnabled, isTrue);
    expect(s.supporterUnlocked, isFalse);
  });

  test('sentenceFill defaults to rules', () async {
    final file = File('${tmp.path}/settings.json');
    for (final json in [null, '{}', '{"sentenceFill":"nonsense"}']) {
      if (json != null) file.writeAsStringSync(json);
      final s = await SettingsStore(tmp).load();
      expect(s.sentenceFill, SentenceFill.rules, reason: '$json');
    }
  });

  test('sentenceFill round-trips', () async {
    final store = SettingsStore(tmp);
    await store.save(const Settings(sentenceFill: SentenceFill.off));
    expect((await store.load()).sentenceFill, SentenceFill.off);
  });

  test('corrupt settings.json is set aside and defaults returned', () async {
    File('${tmp.path}/settings.json').writeAsStringSync('{not json');
    final s = await SettingsStore(tmp).load();
    expect(s.telemetryEnabled, isTrue);
    expect(File('${tmp.path}/settings.json.corrupt').existsSync(), isTrue);
  });

  test(
      'valid JSON with wrong-typed values is treated as corrupt: '
      'defaults returned, no throw, file quarantined', () async {
    File('${tmp.path}/settings.json')
        .writeAsStringSync('{"telemetryEnabled": "false", "supporterUnlocked": 1}');
    final s = await SettingsStore(tmp).load();
    expect(s.telemetryEnabled, isTrue);
    expect(s.supporterUnlocked, isFalse);
    expect(File('${tmp.path}/settings.json.corrupt').existsSync(), isTrue);
  });

  test('notifier loads, mutates, persists', () async {
    final container = ProviderContainer(overrides: [
      settingsStoreProvider.overrideWithValue(SettingsStore(tmp)),
    ]);
    addTearDown(container.dispose);
    await container.read(settingsProvider.future);
    await container.read(settingsProvider.notifier).setTelemetryEnabled(false);
    await container.read(settingsProvider.notifier).setSupporterUnlocked(true);
    expect(container.read(settingsProvider).value!.telemetryEnabled, isFalse);
    final raw = jsonDecode(File('${tmp.path}/settings.json').readAsStringSync())
        as Map<String, dynamic>;
    expect(raw['telemetryEnabled'], false);
    expect(raw['supporterUnlocked'], true);
  });
}
