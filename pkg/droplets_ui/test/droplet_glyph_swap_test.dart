import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_animated_swap.dart';
import 'package:droplets_ui/src/controls/droplet_content_swap.dart';
import 'package:droplets_ui/src/controls/droplet_glyph_swap.dart';

DropletGlyphSwap _swapRender(WidgetTester tester, Finder root) {
  final finder = find.descendant(
    of: root,
    matching: find.byWidgetPredicate(
      (w) =>
          w.runtimeType.toString() == '_SwapPaint' ||
          w.runtimeType.toString() == '_SwapIn',
    ),
  );
  return tester.renderObject(finder) as DropletGlyphSwap;
}

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    Directionality(
      textDirection: direction,
      child: Center(
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 20, color: Color(0xff111111)),
          child: child,
        ),
      ),
    );

void main() {
  testWidgets(
    'content and animated swap preserve distinct mixin hook contracts',
    (tester) async {
      await tester.pumpWidget(
        _host(const DropletContentSwap(child: Text('Save'))),
      );
      await tester.pumpWidget(
        _host(const DropletContentSwap(child: Text('Done'))),
      );
      await tester.pump();
      final content = _swapRender(tester, find.byType(DropletContentSwap));
      expect(content.blurThreshold, .001);
      expect(content.darkenThreshold, 1);
      expect(content.swapBoundsInflation, 32);
      expect(content.paintBounds, (Offset.zero & content.size).inflate(32));
      expect(content.isValidGlyphText('Save'), isTrue);
      expect(content.isValidGlyphText('Caf\u00e9'), isFalse);
      expect(content.isValidGlyphText('A' * 25), isFalse);
      expect(content.isValidGlyphText(''), isFalse);

      final contentFilter = content.swapFilter(.9995, .005, darken: true);
      expect(contentFilter.imageFilter, isNotNull);
      expect(contentFilter.colorFilter, isNotNull);

      await tester.pumpAndSettle();
      expect(content.paintBounds, Offset.zero & content.size);

      await tester.pumpWidget(
        _host(const DropletAnimatedSwap(child: Text('Play', key: ValueKey(1)))),
      );
      await tester.pumpWidget(
        _host(
          const DropletAnimatedSwap(child: Text('Pause', key: ValueKey(2))),
        ),
      );
      await tester.pump();
      final animated = _swapRender(tester, find.byType(DropletAnimatedSwap));
      expect(animated.blurThreshold, .01);
      expect(animated.darkenThreshold, .999);
      expect(animated.swapBoundsInflation, 36);
      expect(animated.paintBounds, (Offset.zero & animated.size).inflate(36));
      expect(animated.isValidGlyphText('Pause'), isTrue);
      expect(animated.isValidGlyphText('Caf\u00e9'), isTrue);
      expect(animated.isValidGlyphText('A' * 25), isTrue);
      expect(animated.isValidGlyphText('e\u0301x'), isFalse);

      final animatedFilter = animated.swapFilter(.9995, .005, darken: true);
      expect(animatedFilter.imageFilter, isNull);
      expect(animatedFilter.colorFilter, isNull);

      await tester.pumpAndSettle();
      expect(animated.paintBounds, Offset.zero & animated.size);
    },
  );

  testWidgets('glyph planning preserves paragraph direction and caches spans', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const DropletAnimatedSwap(child: Text('Play', key: ValueKey('a'))),
        direction: TextDirection.rtl,
      ),
    );
    await tester.pumpWidget(
      _host(
        const DropletAnimatedSwap(child: Text('Pause', key: ValueKey('b'))),
        direction: TextDirection.rtl,
      ),
    );
    await tester.pump();
    final swap = _swapRender(tester, find.byType(DropletAnimatedSwap));
    final paragraph = tester.renderObject<RenderParagraph>(find.text('Pause'));
    expect(paragraph.textDirection, TextDirection.rtl);
    final glyphs = swap.planGlyphs(paragraph);
    expect(glyphs, isNotNull);
    expect(glyphs!.length, 5);
    expect(glyphs.first.painter.textDirection, TextDirection.rtl);
    expect(swap.planGlyphs(paragraph), same(glyphs));
    swap.clearGlyphs();
    swap.markNeedsPaint();
    await tester.pump(const Duration(milliseconds: 16));
    expect(swap.planGlyphs(paragraph), isNot(same(glyphs)));
    await tester.pumpAndSettle();
  });
}
