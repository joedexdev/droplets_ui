import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

List<ui.Image> observeImageAllocations(int width, int height) {
  final created = <ui.Image>[];
  final previous = ui.Image.onCreate;
  ui.Image.onCreate = (image) {
    previous?.call(image);
    if (image.width == width && image.height == height) created.add(image);
  };
  addTearDown(() => ui.Image.onCreate = previous);
  return created;
}
