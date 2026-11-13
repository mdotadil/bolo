import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/core_vocab.dart';

final coreVocabSourceProvider = Provider<Future<String> Function()>(
  (_) =>
      () => rootBundle.loadString('assets/board/core_board.json'),
);

final coreVocabProvider = FutureProvider<CoreVocab>(
  (ref) async => CoreVocab.fromJson(
    jsonDecode(await ref.read(coreVocabSourceProvider)())
        as Map<String, dynamic>,
  ),
);
