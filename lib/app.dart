import 'package:flutter/material.dart';
import 'features/board_home.dart';
import 'theme.dart';

class BoloApp extends StatelessWidget {
  const BoloApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Bolo',
        debugShowCheckedModeBanner: false,
        theme: boloThemeData(),
        home: const BoardHome(),
      );
}
