/// Back and forward.
library;

import 'package:flutter/material.dart';

import '../page/pages.dart';
import 'navigation.dart';

class HistoryButtons extends StatelessWidget {
  const HistoryButtons({super.key, required this.navigation, required this.pages});
  final Navigation navigation;
  final Pages pages;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([navigation, pages]),
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: navigation.canGoBack ? navigation.back : null,
        ),
        IconButton(
          icon: const Icon(Icons.arrow_forward),
          tooltip: 'Forward',
          onPressed: navigation.canGoForward ? navigation.forward : null,
        ),
      ],
    ),
  );
}
