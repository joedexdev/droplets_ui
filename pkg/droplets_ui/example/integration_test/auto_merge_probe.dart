import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_auto_merge.dart';

// Native integration tests deliberately inspect internal draw/suppression
// witnesses rather than exporting implementation types as public API.
// ignore: invalid_use_of_internal_member
DropletAutoMergeRenderBox autoMergePaint(WidgetTester tester) =>
    tester
    // ignore: invalid_use_of_internal_member
    .renderObject<DropletAutoMergeRenderBox>(find.byType(DropletAutoMergeHost));

Future<void> waitForAutoMerge(
  WidgetTester tester, {
  int count = 2,
  bool matchCount = false,
}) async {
  for (
    var i = 0;
    i < 80 &&
        (autoMergePaint(tester).lastDrawGeometry == null ||
            (matchCount &&
                autoMergePaint(tester).lastSuppressedMembers != count));
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(autoMergePaint(tester).lastDrawGeometry, isNotNull);
  expect(autoMergePaint(tester).lastSuppressedMembers, count);
}

Future<Color> sampleGlobalPixel(
  WidgetTester tester,
  GlobalKey key,
  Offset global,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final local = boundary.globalToLocal(global);
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final index = (local.dy.floor() * image.width + local.dx.floor()) * 4;
      return Color.fromARGB(
        bytes.getUint8(index + 3),
        bytes.getUint8(index),
        bytes.getUint8(index + 1),
        bytes.getUint8(index + 2),
      );
    } finally {
      image.dispose();
    }
  }))!;
}
