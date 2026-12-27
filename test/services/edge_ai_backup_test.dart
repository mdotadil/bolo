import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/services/edge_ai_fill_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('bolo/device');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  late List<MethodCall> calls;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bolo_backup');
    File(
      '${tmp.path}/Qwen3-0.6B.litertlm_1_2_mldrift_weight_cache.bin',
    ).createSync();
    File(
      '${tmp.path}/Qwen3-0.6B.litertlm_1_2_mldrift_program_cache.bin',
    ).createSync();
    File('${tmp.path}/settings.json').createSync();
    Directory('${tmp.path}/Qwen3-0.6B').createSync();
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    tmp.deleteSync(recursive: true);
  });

  Future<void> exclude({bool isIOS = true}) =>
      excludeCachesFromBackup(tmp, 'Qwen3-0.6B.litertlm', isIOS: isIOS);

  test('iOS: the call carries the cache files only', () async {
    await exclude();
    expect(calls.single.method, 'excludeFromBackup');
    expect(
      (calls.single.arguments as Map)['paths'],
      unorderedEquals([
        '${tmp.path}/Qwen3-0.6B.litertlm_1_2_mldrift_weight_cache.bin',
        '${tmp.path}/Qwen3-0.6B.litertlm_1_2_mldrift_program_cache.bin',
      ]),
    );
  });

  test('Android: no call', () async {
    await exclude(isIOS: false);
    expect(calls, isEmpty);
  });

  test('a channel that fails does not throw', () async {
    for (final error in [
      MissingPluginException(),
      PlatformException(code: 'no'),
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => throw error);
      await expectLater(exclude(), completes);
    }
  });
}
