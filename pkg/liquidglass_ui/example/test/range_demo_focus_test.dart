import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show MatrixUtils, SemanticsNode, SemanticsData;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/widgets.dart' show LiquidRangeSlider;
import 'package:liquidglass_ui_example/catalog_demos/range_demo.dart';
import 'package:material_ui/material_ui.dart';

Map<String, SemanticsNode> _endpointNodes(WidgetTester tester) {
  final result = <String, SemanticsNode>{};
  final root = tester
      .renderObject(find.byType(LiquidRangeSlider))
      .owner!
      .semanticsOwner!
      .rootSemanticsNode!;
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.flagsCollection.isSlider) {
      expect(result.containsKey(data.value), isFalse);
      result[data.value] = node;
      expect(data.hasAction(ui.SemanticsAction.increase), isTrue);
      expect(data.hasAction(ui.SemanticsAction.decrease), isTrue);
      expect(node.rect.isEmpty, isFalse);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return result;
}

Map<String, SemanticsData> _endpoints(WidgetTester tester) =>
    _endpointNodes(tester)
        .map((value, node) => MapEntry(value, node.getSemanticsData()));

Offset _actualCenter(SemanticsNode node) {
  var bounds = node.rect;
  for (
    SemanticsNode? current = node;
    current != null;
    current = current.parent
  ) {
    final transform = current.transform;
    if (transform != null) {
      bounds = MatrixUtils.transformRect(transform, bounds);
    }
  }
  return bounds.center;
}

void main() {
  testWidgets('range demo reports real focus and separate native key changes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: RangeDemo())),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Range keyboard focus inactive'),
        findsOneWidget,
      );
      expect(find.text('20 – 70'), findsOneWidget);
      expect(_endpoints(tester).keys, unorderedEquals(['20%', '70%']));

      // Traverse the actual native thumb focus nodes. The wrapper cannot itself
      // receive focus, and no test changes the controlled value directly.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Range keyboard focus active'),
        findsOneWidget,
      );
      expect(
        _endpoints(tester)['20%']!.flagsCollection.isFocused,
        ui.Tristate.isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('25 – 70'), findsOneWidget);
      expect(_endpoints(tester).keys, unorderedEquals(['25%', '70%']));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Range keyboard focus active'),
        findsOneWidget,
      );
      expect(
        _endpoints(tester)['70%']!.flagsCollection.isFocused,
        ui.Tristate.isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('25 – 75'), findsOneWidget);
      expect(_endpoints(tester).keys, unorderedEquals(['25%', '75%']));
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'actual thumb hit followed by native keyboard changes only its endpoint',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 600);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: Center(child: RangeDemo())),
          ),
        );
        await tester.pumpAndSettle();
        final native = find.byType(LiquidRangeSlider);
        for (final (before, after, other) in [
          ('20%', '25%', '70%'),
          ('70%', '75%', '25%'),
        ]) {
          final point = _actualCenter(_endpointNodes(tester)[before]!);
          expect(tester.getRect(native).contains(point), isTrue);
          await tester.tapAt(point);
          await tester.pumpAndSettle();
          expect(
            find.bySemanticsLabel('Range keyboard focus active'),
            findsOneWidget,
          );
          expect(_endpoints(tester).keys, unorderedEquals([before, other]));
          expect(
            _endpoints(tester)[before]!.flagsCollection.isFocused,
            ui.Tristate.isTrue,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
          expect(_endpoints(tester).keys, unorderedEquals([after, other]));
          expect(
            _endpoints(tester)[after]!.flagsCollection.isFocused,
            ui.Tristate.isTrue,
          );
        }
        expect(find.text('25 – 75'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
