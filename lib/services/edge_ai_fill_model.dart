import 'dart:async';

import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:path_provider/path_provider.dart';

import '../features/core_board/fill_ai.dart';

const aiModelFile = 'Gemma3-1B-IT_multi-prefill-seq_q4_ekv4096.litertlm';
const aiModelBytes = 584417280;
const aiModelUrl =
    'https://github.com/mdotadil/bolo/releases/download/models-1/$aiModelFile';

/// An answer that also has to load the model, and every later one.
const aiLoadTimeout = Duration(seconds: 60);
const aiAnswerTimeout = Duration(seconds: 15);

// shortcut: a model file from the documents folder, for device checks while the model is not hosted; delete once aiModelUrl serves it.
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

class EdgeAiFillModel implements FillModel {
  Future<void>? _ready;
  Future<InferenceModel>? _model;
  bool _loaded = false;

  /// Ends when the last generation does: one runs at a time.
  Future<void> _turn = Future.value();
  CancelToken? _cancel;

  Future<void> _init() => _ready ??=
      FlutterEdgeAi.initialize(
        inferenceEngines: const [LiteRtLmEngine()],
      ).catchError((Object e) {
        _ready = null;
        throw e;
      });

  @override
  Future<bool> isInstalled() async {
    await _init();
    // A file without an active model cannot load: install activates it again.
    return await FlutterEdgeAi.isModelInstalled(_installedName) &&
        FlutterEdgeAi.hasActiveModel();
  }

  @override
  Future<void> install(void Function(int percent) onProgress) async {
    final cancel = _cancel = CancelToken();
    await _init();
    final builder = FlutterEdgeAi.installModel(
      modelType: ModelType.gemmaIt,
      fileType: ModelFileType.litertlm,
    );
    if (_localModelFile != '') {
      final docs = await getApplicationDocumentsDirectory();
      await builder
          .fromFile('${docs.path}/$_localModelFile')
          .withCancelToken(cancel)
          .install();
      onProgress(100);
      return;
    }
    await builder
        .fromNetwork(aiModelUrl, expectedSize: aiModelBytes)
        .withProgress(onProgress)
        .withCancelToken(cancel)
        .install();
  }

  @override
  Future<void> cancelInstall() async => _cancel?.cancel('Parent cancelled');

  @override
  Future<void> remove() async {
    await _init();
    // Not awaited: a load that hangs must not hang the remove.
    _model?.then((model) => model.close()).ignore();
    _model = null;
    _loaded = false;
    await FlutterEdgeAi.uninstallModel(_installedName);
  }

  Future<InferenceModel> _load() => _model ??= _open();

  Future<InferenceModel> _open() async {
    try {
      await _init();
      // 1024 is the smallest context the engine takes.
      final model = await FlutterEdgeAi.getActiveModel(maxTokens: 1024);
      _loaded = _model != null; // false when a remove came in between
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
        return text.toString();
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
