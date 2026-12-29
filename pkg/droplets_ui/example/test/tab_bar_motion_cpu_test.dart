import 'package:droplets_ui_example/catalog_variants/tab_bar_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_lens_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_support.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<Map<String, int>> _countRebuilds(Future<void> Function() action) async {
  final counts = <String, int>{};
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    counts[name] = (counts[name] ?? 0) + 1;
  };
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  return counts;
}

void main() {
  testWidgets('floating bar hold frames do not rebuild tabs or glass', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar);
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    // Let press swell finish, then sample the held frames.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final counts = await _countRebuilds(() async {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(
      counts['DropletFloatingTabBar'] ?? 0,
      0,
      reason: 'held frames update only the transform layer',
    );
    expect(counts['Text'] ?? 0, 0);
    expect(counts['TabBarGlyph'] ?? 0, 0);
    expect(counts['TabBarGlassSurface'] ?? 0, 0);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('floating bar drag frames keep tab subtrees untouched', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarLensDemo())),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar).first;
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final counts = await _countRebuilds(() async {
      await gesture.moveBy(const Offset(30, 0));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(
      counts['Text'] ?? 0,
      0,
      reason: 'dragging rebuilds the bar control, not its label children',
    );
    expect(counts['TabBarGlyph'] ?? 0, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
