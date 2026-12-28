import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _solid = DropletMaterial.solid(Color(0xffeceff4));

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    WidgetsApp(
      color: const Color(0xff224466),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      builder: (context, navigator) => MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: direction,
          child: DropletTheme(
            data: const DropletThemeData(
              material: _solid,
              motion: DropletMotion.none,
            ),
            child: navigator!,
          ),
        ),
      ),
      home: Center(child: child),
    );

void main() {
  testWidgets('group text exposes a passive readable semantics node', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    try {
      await tester.pumpWidget(
        _host(
          DropletButtonGroup(
            semanticLabel: 'Text style',
            material: _solid,
            motion: DropletMotion.none,
            children: [
              DropletButtonGroupItem(
                focusNode: first,
                onPressed: () {},
                child: const Text('Bold'),
              ),
              const DropletButtonGroupText('between'),
              const DropletButtonGroupSeparator(),
              DropletButtonGroupItem(
                focusNode: second,
                onPressed: () {},
                child: const Text('Italic'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final label = find.bySemanticsLabel('between');
      expect(label, findsOneWidget);
      final data = tester.getSemantics(label).getSemanticsData();
      expect(data.label, 'between');
      expect(data.flagsCollection.isButton, isFalse);
      expect(data.flagsCollection.isFocused, ui.Tristate.none);
      expect(data.hasAction(ui.SemanticsAction.tap), isFalse);
      expect(
        find.descendant(
          of: find.byType(DropletButtonGroupText),
          matching: find.byType(Focus),
        ),
        findsNothing,
      );
      expect(find.bySemanticsLabel('Text style'), findsOneWidget);
      expect(find.byType(DropletSurface), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('passive labels keep roving focus and one toolbar tab stop', (
    tester,
  ) async {
    final before = FocusNode(debugLabel: 'before');
    final first = FocusNode(debugLabel: 'first');
    final second = FocusNode(debugLabel: 'second');
    final after = FocusNode(debugLabel: 'after');
    addTearDown(before.dispose);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    addTearDown(after.dispose);
    final calls = <String>[];
    Focus outside(FocusNode node, String label) => Focus(
      focusNode: node,
      child: SizedBox(width: 48, height: 48, child: Center(child: Text(label))),
    );

    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            outside(before, 'Before'),
            DropletButtonGroup(
              material: _solid,
              motion: DropletMotion.none,
              children: [
                DropletButtonGroupItem(
                  focusNode: first,
                  onPressed: () => calls.add('first'),
                  child: const Text('First'),
                ),
                const DropletButtonGroupText('Options'),
                const DropletButtonGroupSeparator(),
                const DropletButtonGroupItem(
                  onPressed: null,
                  child: Text('Unavailable'),
                ),
                const DropletButtonGroupText('More'),
                DropletButtonGroupItem(
                  focusNode: second,
                  onPressed: () => calls.add('second'),
                  child: const Text('Second'),
                ),
              ],
            ),
            outside(after, 'After'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    before.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(first.hasFocus, isTrue);
    expect(second.hasFocus, isFalse);
    expect(first.skipTraversal, isFalse);
    expect(second.skipTraversal, isTrue);

    // Tapping a passive label does not activate an action.
    await tester.tap(find.text('Options'));
    await tester.pump();
    expect(calls, isEmpty);

    // Arrows, Home and End skip labels, separators and disabled items.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(second.hasFocus, isTrue);
    expect(first.skipTraversal, isTrue);
    expect(second.skipTraversal, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, ['second']);

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(first.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(second.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(first.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(calls, ['second', 'first']);

    // Only the active item is in the tab order, so Tab leaves the group.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(after.hasFocus, isTrue);
    expect(first.hasFocus, isFalse);
    expect(second.hasFocus, isFalse);

    // The labels are still readable and never focusable.
    expect(first.canRequestFocus, isTrue);
    expect(second.canRequestFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('labels preserve vertical and RTL keyboard navigation', (
    tester,
  ) async {
    for (final variant in [
      (Axis.vertical, TextDirection.ltr, LogicalKeyboardKey.arrowDown),
      (Axis.horizontal, TextDirection.rtl, LogicalKeyboardKey.arrowLeft),
    ]) {
      final (axis, direction, forward) = variant;
      final first = FocusNode();
      final second = FocusNode();
      await tester.pumpWidget(
        _host(
          DropletButtonGroup(
            direction: axis,
            material: _solid,
            motion: DropletMotion.none,
            children: [
              DropletButtonGroupItem(
                focusNode: first,
                onPressed: () {},
                child: const Text('One'),
              ),
              const DropletButtonGroupText('Label'),
              DropletButtonGroupItem(
                focusNode: second,
                onPressed: () {},
                child: const Text('Two'),
              ),
            ],
          ),
          direction: direction,
        ),
      );
      await tester.pumpAndSettle();
      first.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(forward);
      await tester.pumpAndSettle();
      expect(second.hasFocus, isTrue, reason: '$axis $direction');
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(first.hasFocus, isTrue, reason: '$axis $direction');
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      second.dispose();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('group text forwards default and custom style and padding', (
    tester,
  ) async {
    const customStyle = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: Color(0xff123456),
    );
    const customPadding = EdgeInsetsDirectional.only(start: 11, end: 5);
    await tester.pumpWidget(
      _host(
        DropletButtonGroup(
          material: _solid,
          motion: DropletMotion.none,
          children: const [
            DropletButtonGroupText('Default'),
            DropletButtonGroupText(
              'Custom',
              style: customStyle,
              padding: customPadding,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final defaultText = tester.widget<Text>(find.text('Default'));
    expect(defaultText.maxLines, 1);
    expect(defaultText.softWrap, isFalse);
    expect(defaultText.style!.fontSize, 14);
    expect(defaultText.style!.fontWeight, FontWeight.w500);
    expect(
      defaultText.style!.color,
      const Color(0xff18181b).withValues(alpha: .72),
    );
    final defaultPadding = tester.widget<Padding>(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is DropletButtonGroupText && widget.label == 'Default',
            ),
            matching: find.byType(Padding),
          )
          .first,
    );
    expect(defaultPadding.padding, const EdgeInsets.symmetric(horizontal: 8));

    final customText = tester.widget<Text>(find.text('Custom'));
    expect(customText.style, customStyle);
    final customPaddingWidget = tester.widget<Padding>(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is DropletButtonGroupText && widget.label == 'Custom',
            ),
            matching: find.byType(Padding),
          )
          .first,
    );
    expect(customPaddingWidget.padding, customPadding);
    expect(tester.takeException(), isNull);
  });

  testWidgets('group item state overrides paint pressed feedback', (
    tester,
  ) async {
    const idle = Color(0xff111111);
    const pressed = Color(0xff00aa00);
    const overlay = Color(0x80ff0000);
    await tester.pumpWidget(
      _host(
        DropletButtonGroup(
          material: _solid,
          motion: DropletMotion.none,
          children: [
            DropletButtonGroupItem(
              onPressed: () {},
              style: DropletButtonStyle(
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) =>
                      states.contains(WidgetState.pressed) ? pressed : idle,
                ),
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.pressed)
                      ? overlay
                      : const Color(0x00000000),
                ),
              ),
              child: const Text('Pressed'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    Color textColor() =>
        DefaultTextStyle.of(tester.element(find.text('Pressed'))).style.color!;
    expect(textColor(), idle);
    ShapeDecoration decoration() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(DropletActionTarget),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as ShapeDecoration;
    expect(decoration().color, const Color(0x00000000));

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Pressed')),
    );
    await tester.pump();
    expect(textColor(), pressed);
    expect(
      decoration().color,
      Color.alphaBlend(overlay, const Color(0x00000000)),
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(textColor(), idle);
    expect(tester.takeException(), isNull);
  });
}
