import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/services/edge_ai_fill_model.dart';

void main() {
  test(
    'the examples go into the system instruction, words end in an arrow',
    () {
      final prompt = fillPrompt('en');
      final messages = aiFillMessages(prompt.system, prompt.shots, 'I want go');
      expect(
        messages.system,
        '${prompt.system}\n'
        '\n'
        'I want drink juice -> I want to drink juice.\n'
        'you happy -> You are happy.\n'
        'where ball -> Where is the ball?',
      );
      expect(messages.user, 'I want go ->');
    },
  );

  group('files', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('bolo_model'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('matchesSha256', () async {
      final file = File('${tmp.path}/m')..writeAsStringSync('abc');
      const abc =
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      expect(await matchesSha256(file.path, abc), isTrue);
      file.writeAsStringSync('abd');
      expect(await matchesSha256(file.path, abc), isFalse);
    });

    test(
      'deleteModelCaches removes only the files named after the model',
      () async {
        File make(String name) => File('${tmp.path}/$name')..createSync();
        final model = make('Qwen3-0.6B.litertlm');
        final cache = make('Qwen3-0.6B.litertlm_1_613722264.xnnpack_cache');
        final gpu = make('Qwen3-0.6B_1_613722264_mldrift_weight_cache.bin');
        final other = make('settings.json');
        final sub = Directory('${tmp.path}/Qwen3-0.6B')..createSync();
        await deleteModelCaches(tmp, 'Qwen3-0.6B.litertlm');
        expect([model, cache, gpu].where((f) => f.existsSync()), isEmpty);
        expect(other.existsSync(), isTrue);
        expect(sub.existsSync(), isTrue);
      },
    );
  });

  group('orUninstall', () {
    var uninstalls = 0;
    setUp(() => uninstalls = 0);
    Future<void> uninstall() async => uninstalls++;

    test('keeps the file when every step works', () async {
      await orUninstall(() async {}, uninstall);
      expect(uninstalls, 0);
    });

    test('a failed step uninstalls and still throws', () async {
      await expectLater(
        orUninstall(() async => throw StateError('step'), uninstall),
        throwsStateError,
      );
      expect(uninstalls, 1);
    });

    test('a failed uninstall does not hide the first error', () async {
      await expectLater(
        orUninstall(
          () async => throw StateError('step'),
          () async => throw Exception('uninstall'),
        ),
        throwsStateError,
      );
    });
  });

  test('stripThinking', () {
    expect(stripThinking('<think>hm</think>I am hungry.'), 'I am hungry.');
    expect(stripThinking('I am hungry.'), 'I am hungry.');
    expect(stripThinking('<think>never closes'), '');
    expect(stripThinking('A<think>x</think>B<think>y</think>C'), 'ABC');
  });

  // No binding and no plugin here: a native call would throw.
  test('constructing touches nothing', () {
    expect(EdgeAiFillModel.new, returnsNormally);
  });
}
