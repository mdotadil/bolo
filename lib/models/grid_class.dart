import 'dart:ui' show Size;

enum GridClass { phone, tablet }

GridClass gridClassFor(Size size) =>
    size.shortestSide >= 600 ? GridClass.tablet : GridClass.phone;
