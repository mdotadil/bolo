import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:path_provider/path_provider.dart';

import '../features/core_board/fill_ai.dart';
import 'ai_support.dart';

const aiModelFile = 'Qwen3-0.6B.litertlm';
const aiModelBytes = 613722264;
const aiModelSha256 =
    'c5f39b4191926786c3e6668b62af4d6eb15248dfc7a5348252a9b406f33f2108';
const aiModelUrl =
    'https://huggingface.co/litert-community/Qwen3-0.6B/resolve/'
    '8d42ab5f1db14cad987fac57aeb17d070f9e180d/$aiModelFile';

/// An answer that also has to load the model, and every later one.
const aiLoadTimeout = Duration(seconds: 60);
const aiAnswerTimeout = Duration(seconds: 15);

// shortcut: a model file from the documents folder, with no size or hash check, to try other models on a device; delete once the model is settled.
const _localModelFile = String.fromEnvironment('BOLO_AI_MODEL_FILE');
const _installedName = _localModelFile == '' ? aiModelFile : _localModelFile;

/// The plugin sends all that is staged for a turn as one user message, so the
/// examples cannot be turns of their own.
({String system, String user}) aiFillMessages(
  String system,
  List<(String words, String sentence)> shots,
  String words,
) => (
  system: [
    system,
    '',
    for (final (example, sentence) in shots) '$example -> $sentence',
  ].join('\n'),
  user: '$words ->',
);

/// Streams the file, off the UI isolate: it is far too big to read at once.
Future<bool> matchesSha256(String path, String expected) => Isolate.run(
  () async =>
      (await sha256.bind(File(path).openRead()).first).toString() == expected,
);

/// The engine writes caches named after the model, about as large as it, into
/// the support directory.
Stream<File> modelCacheFiles(Directory support, String modelFile) {
  final base = modelFile.replaceFirst(RegExp(r'\.[^.]*$'), '');
  return support
      .list(followLinks: false)
      .where(
        (entry) =>
            entry is File && entry.uri.pathSegments.last.startsWith(base),
      )
      .cast<File>();
}

/// Uninstall leaves the caches.
Future<void> deleteModelCaches(Directory support, String modelFile) async {
  await for (final file in modelCacheFiles(support, modelFile)) {
    try {
      await file.delete();
    } catch (_) {
      // The others still go.
    }
  }
}

/// Keeps the caches out of the iCloud and Finder backup. Android's backup
/// rules already do. Best effort: never throws.
Future<void> excludeCachesFromBackup(
  Directory support,
  String modelFile, {
  required bool isIOS,
}) async {
  if (!isIOS) return;
  try {
    await deviceChannel.invokeMethod<void>('excludeFromBackup', {
      'paths': [
        await for (final file in modelCacheFiles(support, modelFile)) file.path,
      ],
    });
  } catch (_) {}
}

/// Only [install] activates, after the file check, so ours means checked.
bool get _ourModelIsActive =>
    FlutterEdgeAi.activeModelSpec?.files.first.filename == _installedName;

/// For the steps after a full download: when one fails or is cancelled the file
/// goes, because the parent has no Remove button for it.
Future<void> orUninstall(
  Future<void> Function() steps,
  Future<void> Function() uninstall,
) async {
  try {
    await steps();
  } catch (_) {
    try {
      await uninstall();
    } catch (_) {
      // The first error is the one to report.
    }
    rethrow;
  }
}

/// Drops think blocks, one that never closes included.
String stripThinking(String text) =>
    text.replaceAll(RegExp(r'<think>[\s\S]*?(</think>|$)'), '');

class EdgeAiFillModel implements FillModel {
  Future<void>? _ready;
  Future<InferenceModel>? _model;
  bool _loaded = false;

  /// Ends when the last generation does: one runs at a time.
  Future<void> _turn = Future.value();
  CancelToken? _cancel;

  /// Ends when the last install does, its uninstall included: that must not
  /// take the file from a retry.
  Future<void> _install = Future.value();

  Future<void> _init() => _ready ??=
      FlutterEdgeAi.initialize(
        inferenceEngines: const [LiteRtLmEngine()],
        // Two attempts in all: Hugging Face cannot resume, so on Android an attempt that passes 9 minutes starts again from zero.
        maxDownloadRetries: 2,
      ).catchError((Object e) {
        _ready = null;
        throw e;
      });

  @override
  Future<bool> isInstalled() async {
    await _init();
    // A file that is not the active model has not passed its check: install
    // checks and activates it, without a second download.
    return await FlutterEdgeAi.isModelInstalled(_installedName) &&
        _ourModelIsActive;
  }

  @override
  Future<bool> isBundled() async {
    try {
      // The file is not in git: a build that has it carries the model, and
      // any other build downloads it (android/app/src/main/assets/models/,
      // which the iOS "Bundle AI model" build phase reads too).
      return await deviceChannel.invokeMethod<bool>(
            'hasBundledModel',
            aiModelFile,
          ) ??
          false;
    } on MissingPluginException {
      return false; // no such call here (a test, the desktop): it downloads
    }
  }

  @override
  Future<void> install(void Function(int percent) onProgress) {
    final cancel = _cancel = CancelToken();
    final done = _install.then((_) => _runInstall(onProgress, cancel));
    _install = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _runInstall(
    void Function(int percent) onProgress,
    CancelToken cancel,
  ) async {
    await _init();
    builder() => FlutterEdgeAi.installModel(
      // Not qwen3: the plugin would append " /no_think" to the user text, which lowers answer quality (measured 2026-12-28).
      modelType: ModelType.general,
      fileType: ModelFileType.litertlm,
    );
    if (_localModelFile != '') {
      final docs = await getApplicationDocumentsDirectory();
      await builder()
          .fromFile('${docs.path}/$_localModelFile')
          .withCancelToken(cancel)
          .install();
      onProgress(100);
      return;
    }
    final bundled = await isBundled();
    final source = bundled
        // Not fromAsset: its copy sends one event per kilobyte, which took
        // over 8 minutes on the emulator (2026-12-28). This one has no progress.
        ? builder().fromBundled(aiModelFile)
        : builder()
              .fromNetwork(aiModelUrl, expectedSize: aiModelBytes)
              // 100 is for a checked, active model.
              .withProgress((percent) => onProgress(percent.clamp(0, 99)));
    final installed = await source
        .withCancelToken(cancel)
        .install(activate: false);
    await orUninstall(() async {
      final path = await FlutterEdgeAi.getModelPath(_installedName);
      if (!await matchesSha256(path, aiModelSha256)) {
        throw StateError('The model file does not match its SHA-256');
      }
      cancel.throwIfCancelled();
      if (bundled) {
        // A bundled model has no id to activate by. A second install copies
        // nothing and makes it active.
        await builder().fromBundled(aiModelFile).install();
      } else {
        await FlutterEdgeAi.activateModel(installed.installationId);
      }
      cancel.throwIfCancelled(); // a Cancel during the activation
    }, () => FlutterEdgeAi.uninstallModel(_installedName));
    onProgress(100);
  }

  @override
  Future<void> cancelInstall() async => _cancel?.cancel('Parent cancelled');

  @override
  Future<void> remove() async {
    await _init();
    // Not awaited: the uninstall below waits for a load in flight and closes
    // the model itself.
    _model?.then((model) => model.close()).ignore();
    _model = null;
    _loaded = false;
    try {
      await FlutterEdgeAi.uninstallModel(_installedName);
    } finally {
      try {
        await deleteModelCaches(
          await getApplicationSupportDirectory(),
          _installedName,
        );
      } catch (_) {
        // A cache left behind must not fail the remove.
      }
    }
  }

  Future<InferenceModel> _load() => _model ??= _open();

  Future<InferenceModel> _open() async {
    try {
      await _init();
      if (!_ourModelIsActive) throw StateError('No checked model');
      // 1024 is the smallest context the engine takes.
      final model = await FlutterEdgeAi.getActiveModel(maxTokens: 1024);
      _loaded = _model != null; // false when a remove came in between
      // The load wrote the caches. Not awaited: no answer waits for this.
      getApplicationSupportDirectory()
          .then(
            (support) => excludeCachesFromBackup(
              support,
              _installedName,
              isIOS: Platform.isIOS,
            ),
          )
          .ignore();
      return model;
    } catch (_) {
      _model = null;
      rethrow;
    }
  }

  @override
  Future<String> answer({
    required String system,
    required List<(String words, String sentence)> shots,
    required String words,
  }) {
    // A call that waits on an unfinished load gets the load's time too.
    final limit = _loaded ? aiAnswerTimeout : aiLoadTimeout;
    final messages = aiFillMessages(system, shots, words);
    var gaveUp = false;
    InferenceChat? chat;
    void check() {
      if (gaveUp) throw TimeoutException('AI answer', limit);
    }

    Future<String> run() async {
      check();
      final model = await _load();
      check();
      final opened = chat = await model.openChat(
        temperature: 0,
        topK: 1,
        maxOutputTokens: 48,
        enableThinking: false,
        systemInstruction: messages.system,
      );
      try {
        check();
        await opened.addQueryChunk(
          Message.text(text: messages.user, isUser: true),
        );
        check();
        final text = StringBuffer();
        await for (final part in opened.generateChatResponseAsync()) {
          if (part is TextResponse) text.write(part.token);
        }
        check();
        return stripThinking(text.toString());
      } finally {
        await opened.close();
      }
    }

    final done = _turn.then((_) => run());
    _turn = done.then((_) {}, onError: (_) {});
    return done.timeout(
      limit,
      onTimeout: () {
        gaveUp = true;
        final open = chat;
        if (open != null) _stop(open).ignore();
        throw TimeoutException('AI answer', limit);
      },
    );
  }

  Future<void> _stop(InferenceChat chat) async {
    await chat.stopGeneration();
    await chat.close();
  }
}
