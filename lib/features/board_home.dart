import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/board.dart';
import 'board/board_providers.dart';
import 'board/board_screen.dart';
import 'core_board/core_board_screen.dart';

List<DeviceOrientation> orientationsFor(BoardStyle style) =>
    style == BoardStyle.core
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.portraitUp];

/// Opens the board the family chose, in its orientation.
class BoardHome extends ConsumerWidget {
  const BoardHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(
      boardNotifierProvider.select((b) => b.valueOrNull?.boardStyle),
    );
    // Fires on first data (null -> style) and on every later style change.
    ref.listen<BoardStyle?>(
      boardNotifierProvider.select((b) => b.valueOrNull?.boardStyle),
      (prev, next) {
        if (next != null && next != prev) {
          SystemChrome.setPreferredOrientations(orientationsFor(next));
        }
      },
    );
    if (style == null) return const SizedBox.expand();
    return style == BoardStyle.core
        ? const CoreBoardScreen()
        : const BoardScreen();
  }
}
