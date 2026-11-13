import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/telemetry_service.dart';
import '../board/board_providers.dart';
import 'photo_picker.dart';

/// Saves a picked photo word; false means nothing was saved. Defaults to a
/// Simple card in [categoryId].
typedef AddCardSave = Future<bool> Function(String label, String photoPath);

void showAddCardSheet(BuildContext context, WidgetRef ref, String categoryId,
    {AddCardSave? onSave}) {
  final save = onSave ??
      (label, path) async {
        await ref.read(boardNotifierProvider.notifier).addCustomCard(
            categoryId: categoryId, label: label, photoPath: path);
        return true;
      };
  final controller = TextEditingController();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsetsDirectional.only(
          start: 16,
          end: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          key: const ValueKey('add-card-label'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Word to speak'),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('add-card-camera'),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Take photo'),
              onPressed: () => _pick(sheetContext, ref, save,
                  controller.text,
                  fromCamera: true),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('add-card-gallery'),
              icon: const Icon(Icons.photo_outlined),
              label: const Text('Choose photo'),
              onPressed: () => _pick(sheetContext, ref, save,
                  controller.text,
                  fromCamera: false),
            ),
          ),
        ]),
      ]),
    ),
  );
}

Future<void> _pick(BuildContext sheetContext, WidgetRef ref, AddCardSave save,
    String label,
    {required bool fromCamera}) async {
  final trimmed = label.trim();
  if (trimmed.isEmpty) return;
  final path = await ref.read(photoPickerProvider).pickPhoto(
      fromCamera: fromCamera,
      saveDir: ref.read(boardStoreProvider).photosDir);
  if (path == null) return; // user cancelled the picker
  if (await save(trimmed, path)) {
    ref.read(telemetryProvider).log(ParentEvent.customCardAdded);
  }
  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
}
