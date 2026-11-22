import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the app's real fonts (and the icon font) into a widget test, so
/// screenshots look like the phone instead of the test font's boxes.
Future<void> loadRealFonts() async {
  final hind = FontLoader('HindVadodara');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    hind.addFont(rootBundle.load('assets/fonts/HindVadodara-$w.ttf'));
  }
  await hind.load();
  await (FontLoader('Saira')..addFont(rootBundle.load('assets/fonts/Saira-Italic-Variable.ttf'))).load();
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/root/sdk/flutter';
  final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync();
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(icons.buffer)))).load();
}
