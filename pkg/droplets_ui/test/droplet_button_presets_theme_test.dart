import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _sceneMaterial = DropletMaterial.solid(Color(0xffeceff4));
const _icon = IconData(0xe047, fontFamily: 'MaterialIcons');

Widget _host(Widget child, {DropletThemeData? theme}) => MediaQuery(
  data: const MediaQueryData(disableAnimations: true),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: theme == null ? child : DropletTheme(data: theme, child: child),
    ),
  ),
);

DropletActionTarget _targetOf(WidgetTester tester, Key key) =>
    tester.widget<DropletActionTarget>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(DropletActionTarget),
      ),
    );

DropletSurface _surfaceOf(WidgetTester tester, Key key) =>
    tester.widget<DropletSurface>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(DropletSurface),
      ),
    );

void main() {
  test('styleFrom wraps each plain value and preserves omitted fields', () {
    const color = Color(0xff123456);
    const ink = Color(0xffabcdef);
    const textStyle = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
    const padding = EdgeInsets.all(7);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(9)),
    );
    const side = BorderSide(color: ink, width: 2);
    const minimum = Size(10, 20);
    const fixed = Size(30, 40);
    const maximum = Size(50, 60);

    final style = DropletButton.styleFrom(
      textStyle: textStyle,
      foregroundColor: color,
      backgroundColor: ink,
      overlayColor: color,
      iconColor: ink,
      iconSize: 22,
      padding: padding,
      shape: shape,
      side: side,
      minimumSize: minimum,
      fixedSize: fixed,
      maximumSize: maximum,
      alignment: Alignment.topLeft,
    );
    final states = {WidgetState.pressed, WidgetState.disabled};
    expect(style.textStyle!.resolve(states), textStyle);
    expect(style.foregroundColor!.resolve(states), color);
    expect(style.backgroundColor!.resolve(states), ink);
    expect(style.overlayColor!.resolve(states), color);
    expect(style.iconColor!.resolve(states), ink);
    expect(style.iconSize!.resolve(states), 22);
    expect(style.padding!.resolve(states), padding);
    expect(style.shape!.resolve(states), shape);
    expect(style.side!.resolve(states), side);
    expect(style.minimumSize!.resolve(states), minimum);
    expect(style.fixedSize!.resolve(states), fixed);
    expect(style.maximumSize!.resolve(states), maximum);
    expect(style.alignment, Alignment.topLeft);

    final empty = DropletButton.styleFrom();
    expect(empty.textStyle, isNull);
    expect(empty.foregroundColor, isNull);
    expect(empty.backgroundColor, isNull);
    expect(empty.overlayColor, isNull);
    expect(empty.iconColor, isNull);
    expect(empty.iconSize, isNull);
    expect(empty.padding, isNull);
    expect(empty.shape, isNull);
    expect(empty.side, isNull);
    expect(empty.minimumSize, isNull);
    expect(empty.fixedSize, isNull);
    expect(empty.maximumSize, isNull);
    expect(empty.alignment, isNull);

    // Subclass helpers delegate to the same constant-override builder.
    expect(
      DropletFilledButton.styleFrom(foregroundColor: color).foregroundColor!
          .resolve({}),
      color,
    );
    expect(DropletOutlinedButton.styleFrom(side: side).side!.resolve({}), side);
    expect(
      DropletTextButton.styleFrom(padding: padding).padding!.resolve({}),
      padding,
    );
    expect(DropletIconButton.styleFrom(iconSize: 19).iconSize!.resolve({}), 19);
  });

  testWidgets('size presets control target size, padding and typography', (
    tester,
  ) async {
    final expected = <DropletSize?, (double, EdgeInsets, double)>{
      DropletSize.small: (32, const EdgeInsets.symmetric(horizontal: 12), 12),
      DropletSize.medium: (48, const EdgeInsets.symmetric(horizontal: 20), 14),
      null: (48, const EdgeInsets.symmetric(horizontal: 20), 14),
      DropletSize.large: (56, const EdgeInsets.symmetric(horizontal: 24), 16),
    };
    final children = <Widget>[];
    var index = 0;
    for (final entry in expected.entries) {
      final key = ValueKey('size-$index');
      index++;
      children.add(
        DropletButton(
          key: key,
          size: entry.key,
          onPressed: () {},
          motion: DropletMotion.none,
          child: const Text('Label'),
        ),
      );
    }
    await tester.pumpWidget(
      _host(
        Column(mainAxisSize: MainAxisSize.min, children: children),
        theme: const DropletThemeData(
          material: _sceneMaterial,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    index = 0;
    for (final entry in expected.entries) {
      final key = ValueKey('size-$index');
      final target = _targetOf(tester, key);
      final (height, padding, fontSize) = entry.value;
      expect(target.style.minimumSize!.resolve({}), Size(height, height));
      expect(target.style.padding!.resolve({}), padding);
      expect(target.style.textStyle!.resolve({})!.fontSize, fontSize);
      expect(
        tester.getSize(find.byKey(key)).height,
        greaterThanOrEqualTo(height),
      );
      index++;
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('size and variant constructors forward through subclasses', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropletButton.icon(
              key: const ValueKey('icon'),
              size: DropletSize.large,
              variant: DropletButtonVariant.prominent,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              label: const Text('Icon'),
              motion: DropletMotion.none,
            ),
            DropletFilledButton(
              key: const ValueKey('filled'),
              size: DropletSize.small,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Filled'),
            ),
            DropletFilledButton.icon(
              key: const ValueKey('filled-icon'),
              size: DropletSize.small,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              label: const Text('Filled icon'),
              motion: DropletMotion.none,
            ),
            DropletFilledButton.tonal(
              key: const ValueKey('tonal'),
              size: DropletSize.large,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Tonal'),
            ),
            DropletFilledButton.tonalIcon(
              key: const ValueKey('tonal-icon'),
              size: DropletSize.small,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              label: const Text('Tonal icon'),
              motion: DropletMotion.none,
            ),
            DropletOutlinedButton(
              key: const ValueKey('outlined'),
              size: DropletSize.large,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Outlined'),
            ),
            DropletOutlinedButton.icon(
              key: const ValueKey('outlined-icon'),
              size: DropletSize.small,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              label: const Text('Outlined icon'),
              motion: DropletMotion.none,
            ),
            DropletTextButton(
              key: const ValueKey('text'),
              size: DropletSize.large,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Text'),
            ),
            DropletTextButton.icon(
              key: const ValueKey('text-icon'),
              size: DropletSize.small,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              label: const Text('Text icon'),
              motion: DropletMotion.none,
            ),
            DropletIconButton(
              key: const ValueKey('icon-button'),
              size: DropletSize.small,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              motion: DropletMotion.none,
            ),
          ],
        ),
        theme: const DropletThemeData(
          material: _sceneMaterial,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      _targetOf(tester, const ValueKey('icon')).style.minimumSize!.resolve({}),
      const Size(56, 56),
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('icon'),
      ).style.foregroundColor!.resolve({}),
      const Color(0xffffffff),
    );
    for (final key in const [
      ValueKey('filled'),
      ValueKey('filled-icon'),
      ValueKey('tonal-icon'),
      ValueKey('outlined-icon'),
      ValueKey('text-icon'),
      ValueKey('icon-button'),
    ]) {
      expect(
        _targetOf(tester, key).style.minimumSize!.resolve({}),
        const Size(32, 32),
      );
    }
    expect(
      _targetOf(tester, const ValueKey('tonal')).style.minimumSize!.resolve({}),
      const Size(56, 56),
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('outlined'),
      ).style.minimumSize!.resolve({}),
      const Size(56, 56),
    );
    expect(
      _targetOf(tester, const ValueKey('text')).style.minimumSize!.resolve({}),
      const Size(56, 56),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('variant presets select distinct emphasis and override kind', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropletButton(
              key: const ValueKey('standard'),
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Standard'),
            ),
            DropletButton(
              key: const ValueKey('prominent'),
              variant: DropletButtonVariant.prominent,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Prominent'),
            ),
            DropletButton(
              key: const ValueKey('subtle'),
              variant: DropletButtonVariant.subtle,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Subtle'),
            ),
            DropletFilledButton(
              key: const ValueKey('filled-standard'),
              variant: DropletButtonVariant.standard,
              onPressed: () {},
              motion: DropletMotion.none,
              child: const Text('Filled standard'),
            ),
          ],
        ),
        theme: const DropletThemeData(
          material: _sceneMaterial,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    const onSurface = Color(0xff18181b);
    const onPrimary = Color(0xffffffff);
    const onSecondaryContainer = Color(0xff14254c);
    expect(
      _targetOf(
        tester,
        const ValueKey('standard'),
      ).style.foregroundColor!.resolve({}),
      onSurface,
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('prominent'),
      ).style.foregroundColor!.resolve({}),
      onPrimary,
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('prominent'),
      ).style.foregroundColor!.resolve({WidgetState.disabled}),
      const Color(0xff18181b).withValues(alpha: .38),
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('subtle'),
      ).style.foregroundColor!.resolve({}),
      onSecondaryContainer,
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('filled-standard'),
      ).style.foregroundColor!.resolve({}),
      onSurface,
    );
    // Variant defaults tint the shared material without changing the rest of
    // the material profile.
    expect(
      _surfaceOf(tester, const ValueKey('prominent')).material!.tint,
      const Color(0xff155dfc).withValues(alpha: .9),
    );
    expect(
      _surfaceOf(tester, const ValueKey('subtle')).material!.tint,
      const Color(0xffdce6ff).withValues(alpha: .9),
    );
    expect(
      _surfaceOf(tester, const ValueKey('filled-standard')).material!.tint,
      _sceneMaterial.tint,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'explicit style overrides theme style which overrides presets/materials',
    (tester) async {
      const themeColor = Color(0xff8e24aa);
      const themePressed = Color(0xff4a148c);
      const explicitColor = Color(0xffff9800);
      const themePadding = EdgeInsets.all(6);
      const explicitPadding = EdgeInsets.all(3);
      const themedShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      );
      const themedForeground = WidgetStateProperty<Color?>.fromMap(
        <WidgetStatesConstraint, Color>{
          WidgetState.pressed: themePressed,
          WidgetState.any: themeColor,
        },
      );
      const themedOverlay = WidgetStateProperty<Color?>.fromMap(
        <WidgetStatesConstraint, Color>{
          WidgetState.pressed: Color(0xffffff00),
          WidgetState.any: Color(0x00000000),
        },
      );
      final theme = DropletThemeData(
        material: _sceneMaterial,
        buttonMaterial: const DropletMaterial.solid(Color(0xff2e7d32)),
        buttonStyle: const DropletButtonStyle(
          foregroundColor: themedForeground,
          overlayColor: themedOverlay,
          padding: WidgetStatePropertyAll(themePadding),
          shape: WidgetStatePropertyAll(themedShape),
        ),
        motion: DropletMotion.none,
      );
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropletButton(
                key: const ValueKey('theme'),
                size: DropletSize.large,
                variant: DropletButtonVariant.prominent,
                onPressed: () {},
                motion: DropletMotion.none,
                child: const Text('Theme'),
              ),
              DropletButton(
                key: const ValueKey('explicit'),
                size: DropletSize.small,
                variant: DropletButtonVariant.subtle,
                style: DropletButton.styleFrom(
                  foregroundColor: explicitColor,
                  padding: explicitPadding,
                ),
                onPressed: () {},
                motion: DropletMotion.none,
                child: const Text('Explicit'),
              ),
              const DropletTheme(
                data: DropletThemeData(
                  material: DropletMaterial.solid(Color(0xff1565c0)),
                  motion: DropletMotion.none,
                ),
                child: DropletButton(
                  key: ValueKey('nested-general'),
                  onPressed: _noop,
                  motion: DropletMotion.none,
                  child: Text('Nested'),
                ),
              ),
            ],
          ),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();

      final themed = _targetOf(tester, const ValueKey('theme'));
      expect(themed.style.foregroundColor!.resolve({}), themeColor);
      expect(
        themed.style.foregroundColor!.resolve({WidgetState.pressed}),
        themePressed,
      );
      expect(themed.style.padding!.resolve({}), themePadding);
      expect(themed.style.shape!.resolve({}), themedShape);
      expect(
        themed.style.overlayColor!.resolve({WidgetState.pressed}),
        const Color(0xffffff00),
      );
      // Fields absent from theme style fall through to the size preset.
      expect(themed.style.minimumSize!.resolve({}), const Size(56, 56));
      expect(
        _surfaceOf(tester, const ValueKey('theme')).material!.tint,
        const Color(0xff2e7d32),
      );
      // The native face is transparent by default so the optical body shows.
      expect(
        themed.style.backgroundColor!.resolve({}),
        const Color(0x00000000),
      );

      final explicit = _targetOf(tester, const ValueKey('explicit'));
      // Explicit plain fields win even in states covered by the theme.
      expect(explicit.style.foregroundColor!.resolve({}), explicitColor);
      expect(
        explicit.style.foregroundColor!.resolve({WidgetState.pressed}),
        explicitColor,
      );
      expect(explicit.style.padding!.resolve({}), explicitPadding);
      // Unspecified explicit fields still inherit the theme, then presets.
      expect(explicit.style.shape!.resolve({}), themedShape);
      expect(explicit.style.minimumSize!.resolve({}), const Size(32, 32));
      expect(
        explicit.style.overlayColor!.resolve({WidgetState.pressed}),
        const Color(0xffffff00),
      );
      expect(
        _surfaceOf(tester, const ValueKey('explicit')).material!.tint,
        const Color(0xff2e7d32),
      );

      // A nested general theme replaces the component theme scope rather than
      // leaking outer button overrides into its subtree.
      final nested = _targetOf(tester, const ValueKey('nested-general'));
      expect(
        nested.style.foregroundColor!.resolve({}),
        const Color(0xff18181b),
      );
      expect(
        nested.style.padding!.resolve({}),
        const EdgeInsets.symmetric(horizontal: 20),
      );
      expect(nested.style.minimumSize!.resolve({}), const Size(48, 48));
      expect(
        _surfaceOf(tester, const ValueKey('nested-general')).material!.tint,
        const Color(0xff1565c0),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'each style field resolves independently across explicit and theme layers',
    (tester) async {
      const themeText = TextStyle(fontSize: 13, fontWeight: FontWeight.w500);
      const themeInk = Color(0xff102030);
      const themeBackground = Color(0xff203040);
      const themeOverlay = Color(0xff304050);
      const themeIcon = Color(0xff405060);
      const themePadding = EdgeInsets.all(9);
      const themeShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(11)),
      );
      const themeSide = BorderSide(color: Color(0xff506070), width: 1);
      const themeMinimum = Size(44, 45);
      const themeFixed = Size(130, 60);
      const themeMaximum = Size(220, 90);
      const explicitText = TextStyle(fontSize: 19, fontWeight: FontWeight.w800);
      const explicitInk = Color(0xffa01020);
      const explicitBackground = Color(0xffb02030);
      const explicitOverlay = Color(0xffc03040);
      const explicitIcon = Color(0xffd04050);
      const explicitPadding = EdgeInsets.all(17);
      const explicitShape = StadiumBorder(
        side: BorderSide(color: Color(0xffe05060), width: 2),
      );
      const explicitSide = BorderSide(color: Color(0xfff06070), width: 4);
      const explicitMinimum = Size(55, 56);
      const explicitFixed = Size(150, 64);
      const explicitMaximum = Size(260, 100);
      final themeStyle = DropletButtonStyle(
        textStyle: const WidgetStatePropertyAll(themeText),
        foregroundColor: const WidgetStatePropertyAll(themeInk),
        backgroundColor: const WidgetStatePropertyAll(themeBackground),
        overlayColor: const WidgetStatePropertyAll(themeOverlay),
        iconColor: const WidgetStatePropertyAll(themeIcon),
        iconSize: const WidgetStatePropertyAll(21),
        padding: const WidgetStatePropertyAll(themePadding),
        shape: const WidgetStatePropertyAll(themeShape),
        side: const WidgetStatePropertyAll(themeSide),
        minimumSize: const WidgetStatePropertyAll(themeMinimum),
        fixedSize: const WidgetStatePropertyAll(themeFixed),
        maximumSize: const WidgetStatePropertyAll(themeMaximum),
        alignment: AlignmentDirectional.bottomEnd,
      );
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropletButton(
                key: const ValueKey('theme-all'),
                onPressed: _noop,
                motion: DropletMotion.none,
                child: const Text('Theme all'),
              ),
              DropletButton(
                key: const ValueKey('partial-explicit'),
                onPressed: _noop,
                motion: DropletMotion.none,
                style: DropletButton.styleFrom(
                  padding: explicitPadding,
                  alignment: Alignment.topLeft,
                ),
                child: const Text('Partial'),
              ),
              DropletButton(
                key: const ValueKey('explicit-all'),
                onPressed: _noop,
                motion: DropletMotion.none,
                style: DropletButtonStyle(
                  textStyle: const WidgetStatePropertyAll(explicitText),
                  foregroundColor: const WidgetStatePropertyAll(explicitInk),
                  backgroundColor: const WidgetStatePropertyAll(
                    explicitBackground,
                  ),
                  overlayColor: const WidgetStatePropertyAll(explicitOverlay),
                  iconColor: const WidgetStatePropertyAll(explicitIcon),
                  iconSize: const WidgetStatePropertyAll(27),
                  padding: const WidgetStatePropertyAll(explicitPadding),
                  shape: const WidgetStatePropertyAll(explicitShape),
                  side: const WidgetStatePropertyAll(explicitSide),
                  minimumSize: const WidgetStatePropertyAll(explicitMinimum),
                  fixedSize: const WidgetStatePropertyAll(explicitFixed),
                  maximumSize: const WidgetStatePropertyAll(explicitMaximum),
                  alignment: Alignment.topLeft,
                ),
                child: const Text('Explicit all'),
              ),
            ],
          ),
          theme: DropletThemeData(
            material: _sceneMaterial,
            buttonStyle: themeStyle,
            motion: DropletMotion.none,
          ),
        ),
      );
      await tester.pumpAndSettle();
      const states = {WidgetState.pressed, WidgetState.disabled};

      void expectTheme(DropletButtonStyle style) {
        expect(style.textStyle!.resolve(states), themeText);
        expect(style.foregroundColor!.resolve(states), themeInk);
        expect(style.backgroundColor!.resolve(states), themeBackground);
        expect(style.overlayColor!.resolve(states), themeOverlay);
        expect(style.iconColor!.resolve(states), themeIcon);
        expect(style.iconSize!.resolve(states), 21);
        expect(style.shape!.resolve(states), themeShape);
        expect(style.side!.resolve(states), themeSide);
        expect(style.minimumSize!.resolve(states), themeMinimum);
        expect(style.fixedSize!.resolve(states), themeFixed);
        expect(style.maximumSize!.resolve(states), themeMaximum);
      }

      final themed = _targetOf(tester, const ValueKey('theme-all')).style;
      expectTheme(themed);
      expect(themed.padding!.resolve(states), themePadding);
      expect(themed.alignment, AlignmentDirectional.bottomEnd);

      final partial = _targetOf(
        tester,
        const ValueKey('partial-explicit'),
      ).style;
      expectTheme(partial);
      expect(partial.padding!.resolve(states), explicitPadding);
      expect(partial.alignment, Alignment.topLeft);

      final explicit = _targetOf(tester, const ValueKey('explicit-all')).style;
      expect(explicit.textStyle!.resolve(states), explicitText);
      expect(explicit.foregroundColor!.resolve(states), explicitInk);
      expect(explicit.backgroundColor!.resolve(states), explicitBackground);
      expect(explicit.overlayColor!.resolve(states), explicitOverlay);
      expect(explicit.iconColor!.resolve(states), explicitIcon);
      expect(explicit.iconSize!.resolve(states), 27);
      expect(explicit.padding!.resolve(states), explicitPadding);
      expect(explicit.shape!.resolve(states), explicitShape);
      expect(explicit.side!.resolve(states), explicitSide);
      expect(explicit.minimumSize!.resolve(states), explicitMinimum);
      expect(explicit.fixedSize!.resolve(states), explicitFixed);
      expect(explicit.maximumSize!.resolve(states), explicitMaximum);
      expect(explicit.alignment, Alignment.topLeft);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('state-dependent style resolvers paint interactions', (
    tester,
  ) async {
    const idleInk = Color(0xff111111);
    const focusedInk = Color(0xff2244cc);
    const pressedInk = Color(0xffcc2222);
    const idleIcon = Color(0xff333333);
    const focusedIcon = Color(0xff5522aa);
    const pressedIcon = Color(0xffdd6600);
    const idleBackground = Color(0xffabcdef);
    const pressedBackground = Color(0xff123456);
    const pressedOverlay = Color(0x80ff0000);
    const pressedSide = BorderSide(color: Color(0xff00aa55), width: 3);
    final states = WidgetStatesController();
    addTearDown(states.dispose);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      _host(
        DropletButton(
          onPressed: _noop,
          focusNode: focus,
          statesController: states,
          motion: DropletMotion.none,
          style: DropletButtonStyle(
            textStyle: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)
                  : const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? pressedInk
                  : values.contains(WidgetState.focused)
                  ? focusedInk
                  : idleInk,
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? pressedBackground
                  : idleBackground,
            ),
            overlayColor: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? pressedOverlay
                  : const Color(0x00000000),
            ),
            iconColor: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? pressedIcon
                  : values.contains(WidgetState.focused)
                  ? focusedIcon
                  : idleIcon,
            ),
            iconSize: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed) ? 26 : 18,
            ),
            padding: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? const EdgeInsets.all(30)
                  : const EdgeInsets.all(10),
            ),
            shape: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? const CircleBorder()
                  : const StadiumBorder(),
            ),
            side: WidgetStateProperty.resolveWith<BorderSide?>(
              (values) =>
                  values.contains(WidgetState.pressed) ? pressedSide : null,
            ),
            minimumSize: WidgetStateProperty.resolveWith(
              (values) => values.contains(WidgetState.pressed)
                  ? const Size(64, 64)
                  : const Size(48, 48),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [Icon(_icon), SizedBox(width: 4), Text('Styled')],
          ),
        ),
        theme: const DropletThemeData(
          material: _sceneMaterial,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final target = find.byType(DropletActionTarget);
    final targetRect = tester.getRect(target);
    TextStyle textStyle() =>
        DefaultTextStyle.of(tester.element(find.text('Styled'))).style;
    IconThemeData iconTheme() =>
        IconTheme.of(tester.element(find.byIcon(_icon)));
    ShapeDecoration faceDecoration() =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: target,
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as ShapeDecoration;
    ShapeBorder opticalShape() =>
        tester.widget<DropletSurface>(find.byType(DropletSurface)).shape;

    expect(textStyle().color, idleInk);
    expect(textStyle().fontSize, 14);
    expect(textStyle().fontWeight, FontWeight.w600);
    expect(iconTheme().color, idleIcon);
    expect(iconTheme().size, 18);
    expect(faceDecoration().color, idleBackground);
    expect(faceDecoration().shape, const StadiumBorder());
    expect(opticalShape(), const StadiumBorder());

    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(states.value, contains(WidgetState.focused));
    expect(textStyle().color, focusedInk);
    expect(iconTheme().color, focusedIcon);
    expect(faceDecoration().color, idleBackground);
    expect(opticalShape(), const StadiumBorder());

    final gesture = await tester.startGesture(targetRect.center);
    await tester.pump();
    expect(states.value, contains(WidgetState.pressed));
    expect(textStyle().color, pressedInk);
    expect(textStyle().fontSize, 20);
    expect(textStyle().fontWeight, FontWeight.w800);
    expect(iconTheme().color, pressedIcon);
    expect(iconTheme().size, 26);
    expect(
      faceDecoration().color,
      Color.alphaBlend(pressedOverlay, pressedBackground),
    );
    expect(
      faceDecoration().shape,
      const CircleBorder().copyWith(side: pressedSide),
    );
    expect(opticalShape(), const CircleBorder());
    final pressedRect = tester.getRect(target);
    expect(pressedRect.width, greaterThanOrEqualTo(64));
    expect(pressedRect.height, greaterThanOrEqualTo(64));
    expect(pressedRect.width, greaterThan(targetRect.width));
    expect(pressedRect.height, greaterThan(targetRect.height));

    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(states.value, isNot(contains(WidgetState.pressed)));
    expect(textStyle().color, focusedInk);
    expect(iconTheme().size, 18);
    expect(faceDecoration().color, idleBackground);
    expect(opticalShape(), const StadiumBorder());
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon size precedence is style, parameter, theme, then default', (
    tester,
  ) async {
    const themeStyle = DropletButtonStyle(iconSize: WidgetStatePropertyAll(20));
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropletIconButton(
              key: const ValueKey('theme-only'),
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              motion: DropletMotion.none,
            ),
            DropletIconButton(
              key: const ValueKey('parameter'),
              iconSize: 30,
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              motion: DropletMotion.none,
            ),
            DropletIconButton(
              key: const ValueKey('explicit-style'),
              iconSize: 30,
              style: DropletButton.styleFrom(iconSize: 40),
              onPressed: () {},
              icon: const SizedBox.square(dimension: 12),
              motion: DropletMotion.none,
            ),
          ],
        ),
        theme: const DropletThemeData(
          material: _sceneMaterial,
          buttonStyle: themeStyle,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      _targetOf(
        tester,
        const ValueKey('theme-only'),
      ).style.iconSize!.resolve({}),
      20,
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('parameter'),
      ).style.iconSize!.resolve({}),
      30,
    );
    expect(
      _targetOf(
        tester,
        const ValueKey('explicit-style'),
      ).style.iconSize!.resolve({}),
      40,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('button group items honor theme style with item override', (
    tester,
  ) async {
    const themeColor = Color(0xffd81b60);
    const explicitColor = Color(0xff00897b);
    final themeStyle = DropletButtonStyle(
      foregroundColor: const WidgetStatePropertyAll(themeColor),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.pressed)
            ? const Color(0xffffeb3b)
            : const Color(0x00000000),
      ),
      padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
    );
    await tester.pumpWidget(
      _host(
        DropletButtonGroup(
          material: _sceneMaterial,
          motion: DropletMotion.none,
          children: [
            DropletButtonGroupItem(
              key: const ValueKey('group-theme'),
              onPressed: () {},
              child: const Text('Theme'),
            ),
            DropletButtonGroupItem(
              key: const ValueKey('group-explicit'),
              style: DropletButton.styleFrom(
                foregroundColor: explicitColor,
                overlayColor: const Color(0xff43a047),
              ),
              onPressed: () {},
              child: const Text('Explicit'),
            ),
          ],
        ),
        theme: DropletThemeData(
          material: _sceneMaterial,
          buttonStyle: themeStyle,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final themed = _targetOf(tester, const ValueKey('group-theme')).style;
    expect(themed.foregroundColor!.resolve({}), themeColor);
    expect(themed.padding!.resolve({}), const EdgeInsets.all(5));
    expect(
      themed.shape!.resolve({}),
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    );
    expect(
      themed.overlayColor!.resolve({WidgetState.pressed}),
      const Color(0xffffeb3b),
    );
    expect(themed.backgroundColor!.resolve({}), const Color(0x00000000));
    expect(themed.minimumSize!.resolve({}), const Size(48, 48));

    final explicit = _targetOf(tester, const ValueKey('group-explicit')).style;
    expect(explicit.foregroundColor!.resolve({}), explicitColor);
    expect(
      explicit.overlayColor!.resolve({WidgetState.pressed}),
      const Color(0xff43a047),
    );
    expect(explicit.padding!.resolve({}), const EdgeInsets.all(5));
    expect(
      explicit.shape!.resolve({}),
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    );
    expect(explicit.backgroundColor!.resolve({}), const Color(0x00000000));
    expect(tester.takeException(), isNull);
  });

  testWidgets('button group defaults apply without a button theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        DropletButtonGroup(
          material: _sceneMaterial,
          motion: DropletMotion.none,
          children: [
            DropletButtonGroupItem(
              key: const ValueKey('default-item'),
              onPressed: () {},
              child: const Text('Default'),
            ),
          ],
        ),
        theme: const DropletThemeData(
          material: _sceneMaterial,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final style = _targetOf(tester, const ValueKey('default-item')).style;
    expect(style.minimumSize!.resolve({}), const Size(48, 48));
    expect(
      style.padding!.resolve({}),
      const EdgeInsets.symmetric(horizontal: 12),
    );
    expect(style.shape!.resolve({}), const StadiumBorder());
    expect(style.backgroundColor!.resolve({}), const Color(0x00000000));
    expect(
      style.overlayColor!.resolve({WidgetState.hovered}),
      const Color(0x00000000),
    );
    expect(style.overlayColor!.resolve({WidgetState.focused}), isNull);
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
