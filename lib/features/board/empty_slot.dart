import 'package:flutter/widgets.dart';

/// A blank grid cell: keeps every other word in its place.
class EmptySlot extends StatelessWidget {
  const EmptySlot({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
