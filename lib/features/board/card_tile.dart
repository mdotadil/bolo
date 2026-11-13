import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/board.dart';
import '../../theme.dart';

class CardTile extends StatefulWidget {
  const CardTile(
      {super.key,
      required this.card,
      required this.onTap,
      required this.language,
      this.fill,
      this.compact = false});
  final Color? fill;

  /// Small cells (the phone core grid): less padding, smaller label.
  final bool compact;
  final SymbolCard card;
  final VoidCallback onTap;
  final String language;

  @override
  State<CardTile> createState() => _CardTileState();
}

class _CardTileState extends State<CardTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.card.labels[widget.language] ?? widget.card.labels['en'] ?? '';
    final textOnly =
        widget.card.photoPath == null && widget.card.symbolAsset == null;
    final compact = widget.compact;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: _pressed ? BoloTheme.cardPressed : (widget.fill ?? BoloTheme.card),
          border: Border.all(color: BoloTheme.cardBorder, width: 2),
          borderRadius: BorderRadius.circular(16),
        ),
        padding: EdgeInsetsDirectional.all(compact ? 4 : 12),
        child: textOnly
            ? Center(
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: compact ? 16 : 24,
                        fontWeight: FontWeight.w600,
                        color: BoloTheme.text),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis))
            : Column(children: [
                Expanded(child: _image()),
                SizedBox(height: compact ? 2 : 8),
                Text(label,
                    style: TextStyle(
                        fontSize: compact ? 14 : 20,
                        fontWeight: FontWeight.w600,
                        color: BoloTheme.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ]),
      ),
    );
  }

  Widget _image() {
    final photo = widget.card.photoPath;
    if (photo != null) {
      return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(File(photo),
              fit: BoxFit.cover,
              width: double.infinity,
              errorBuilder: (_, _, _) => const SizedBox.shrink()));
    }
    final asset = widget.card.symbolAsset;
    if (asset != null) return SvgPicture.asset(asset);
    return const SizedBox.shrink();
  }
}
