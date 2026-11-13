import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/board.dart';
import '../../theme.dart';

class SentenceBar extends StatelessWidget {
  const SentenceBar({
    super.key,
    required this.words,
    required this.language,
    required this.onSpeak,
    required this.onDeleteLast,
    required this.onClear,
    required this.trailing,
    this.height = 84,
  });

  final List<SymbolCard> words;
  final String language;
  final VoidCallback onSpeak;
  final VoidCallback onDeleteLast;
  final VoidCallback onClear;
  final Widget trailing;

  /// 64 on a phone core board, 84 elsewhere; chip pictures scale with it.
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 4),
      decoration: const BoxDecoration(
        color: BoloTheme.card,
        border: Border(bottom: BorderSide(color: BoloTheme.cardBorder, width: 2)),
      ),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSpeak,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [for (final w in words) _chip(w)],
            ),
          ),
        ),
        _button(Icons.play_arrow_rounded, 'Speak', onSpeak),
        _button(Icons.backspace_outlined, 'Delete last word', onDeleteLast),
        _button(Icons.close_rounded, 'Clear', onClear),
        trailing,
      ]),
    );
  }

  Widget _button(IconData icon, String label, VoidCallback onTap) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: IconButton(
            icon: Icon(icon, color: BoloTheme.text, size: 32), onPressed: onTap),
      );

  Widget _chip(SymbolCard w) {
    final label = w.labels[language] ?? w.labels['en'] ?? '';
    final image = _image(w);
    // picture + 13 sp label fit the chip: 36 px at 84, 26 px at 64
    final picture = height / 2 - 6;
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 2),
      constraints: const BoxConstraints(maxWidth: 96),
      decoration: BoxDecoration(
        color: BoloTheme.card,
        border: Border.all(color: BoloTheme.cardBorder, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (image != null)
          SizedBox(width: picture, height: picture, child: image),
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: BoloTheme.text)),
      ]),
    );
  }

  Widget? _image(SymbolCard w) {
    final photo = w.photoPath;
    final asset = w.symbolAsset;
    if (photo != null) {
      return Image.file(File(photo),
          fit: BoxFit.cover, errorBuilder: (_, _, _) => asset == null
              ? const SizedBox.shrink()
              : SvgPicture.asset(asset));
    }
    return asset == null ? null : SvgPicture.asset(asset);
  }
}
