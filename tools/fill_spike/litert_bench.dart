// Measures sentence quality of a .litertlm model on the Mac with the same
// engine the app uses (litertlm_dart, CPU). Not part of the test suite.
//
// How to run (macOS, after any `flutter test` has built the host library):
//   cp tools/fill_spike/litert_bench.dart test/zz_bench_test.dart
//   mkdir -p LiteRtLm.framework StreamProxy.framework
//   ln -sfn $PWD/build/native_assets/macos/libLiteRtLm.dylib LiteRtLm.framework/LiteRtLm
//   ln -sfn $PWD/build/native_assets/macos/libStreamProxy.dylib StreamProxy.framework/StreamProxy
//   BENCH_MODEL=/path/model.litertlm BENCH_CASES=tools/fill_spike/cases.json \
//     BENCH_OUT=/tmp/out.jsonl BENCH_CACHE=/tmp/bench-cache \
//     flutter test --concurrency=1 test/zz_bench_test.dart
//   python3 tools/fill_spike/score.py /tmp/out.jsonl arrow-sys
// Then delete the copy and the two framework folders.
// Optional: BENCH_FORMATS=a,b  BENCH_LANGS=English,Urdu  BENCH_SAMPLER=default
//
// 'arrow-sys' is the shape the app sends (aiFillMessages).
// ignore_for_file: depend_on_referenced_packages, avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:litertlm_dart/litertlm_dart.dart';

typedef Shot = (String words, String sentence);
typedef Prompt = ({String? system, List<Message> initial, String user});
typedef Format = Prompt Function(String sys, List<Shot> shots, String words);

String _blocks(List<Shot> shots, String a, String b) =>
    [for (final (w, s) in shots) '$a$w\n$b$s'].join('\n\n');

final formats = <String, Format>{
  'arrow-sys': (sys, shots, w) => (
    system: [sys, '', for (final (e, s) in shots) '$e -> $s'].join('\n'),
    initial: const [],
    user: '$w ->',
  ),
  'labels-sys': (sys, shots, w) => (
    system: '$sys\n\nExamples:\n\n${_blocks(shots, 'Words: ', 'Sentence: ')}',
    initial: const [],
    user: 'Words: $w\nSentence:',
  ),
  'labels-strict': (sys, shots, w) => (
    system:
        '$sys Use all of the given words. Never leave out not or no.\n\nExamples:\n\n${_blocks(shots, 'Words: ', 'Sentence: ')}',
    initial: const [],
    user: 'Words: $w\nSentence:',
  ),
  'arrow-strict': (sys, shots, w) => (
    system: [
      '$sys Use all of the given words. Never leave out not or no.',
      '',
      for (final (e, s) in shots) '$e -> $s',
    ].join('\n'),
    initial: const [],
    user: '$w ->',
  ),
};

String _norm(String s) => s
    .replaceAll(RegExp('[.,?!۔؟،"\u064B-\u0652]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .toLowerCase();

void main() {
  final env = Platform.environment;
  final only = env['BENCH_FORMATS']?.split(',');
  test('prompt bench', () async {
    final data =
        jsonDecode(File(env['BENCH_CASES']!).readAsStringSync())
            as Map<String, dynamic>;
    final sysTemplate = data['SYSTEM'] as String;
    final out = File(env['BENCH_OUT']!).openWrite();
    final engine = await Engine.create(
      EngineConfig(
        modelPath: env['BENCH_MODEL']!,
        backend: const Backend.cpu(),
        maxNumTokens: 1024,
        cacheDir: env['BENCH_CACHE']!,
      ),
    );
    final score = <String, Map<String, int>>{};
    for (final MapEntry(key: name, value: format) in formats.entries) {
      if (only != null && !only.contains(name)) continue;
      for (final lang in (data['CASES'] as Map<String, dynamic>).keys) {
        if (env['BENCH_LANGS'] != null && !env['BENCH_LANGS']!.split(',').contains(lang)) continue;
        final sys = sysTemplate.replaceAll('{lang}', lang);
        final shots = [
          for (final s in data['SHOTS'][lang] as List)
            (s[0] as String, s[1] as String),
        ];
        for (final c in data['CASES'][lang] as List) {
          final words = c[0] as String, good = c[1] as String;
          final p = format(sys, shots, words);
          final conversation = await engine.createConversation(
            ConversationConfig(
              systemInstruction: p.system,
              initialMessages: p.initial,
              samplerConfig: switch (env['BENCH_SAMPLER']) {
                'default' => null,
                'gemma' => SamplerConfig(topK: 64, topP: 0.95, temperature: 1, seed: 7),
                'cool' => SamplerConfig(topK: 40, topP: 0.9, temperature: 0.3, seed: 7),
                _ => SamplerConfig(topK: 1, topP: 1, temperature: 0),
              },
              maxOutputTokens: 48,
            ),
          );
          final text = StringBuffer();
          final watch = Stopwatch()..start();
          await for (final piece in conversation.sendMessageStream(
            Message.user(p.user),
            thinkingConfig: ThinkingConfig(enableThinking: false),
          )) {
            text.write(piece.text);
          }
          await conversation.close();
          final answer = text.toString().trim();
          final ok = _norm(answer) == _norm(good);
          (score[name] ??= {})[lang] = (score[name]![lang] ?? 0) + (ok ? 1 : 0);
          out.writeln(
            jsonEncode({
              'format': name,
              'lang': lang,
              'words': words,
              'good': good,
              'answer': answer,
              'ok': ok,
              'ms': watch.elapsedMilliseconds,
            }),
          );
        }
      }
      print('$name: ${score[name]}');
    }
    await out.close();
    await engine.close();
  }, timeout: const Timeout(Duration(minutes: 40)));
}
