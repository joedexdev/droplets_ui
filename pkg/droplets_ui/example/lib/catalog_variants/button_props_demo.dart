import '../catalog_appearance.dart';
import '../catalog_choice.dart';
import '../catalog_icons.dart';

import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_icon.dart';

import '../catalog_demos/button_hit_target.dart';

/// Pinned glass-button-props.tsx: five independently wrapping property rows.
/// The optional settings dialog retains the configurable Flutter specimen
/// without changing the reference's resting composition.
class ButtonPropsDemo extends StatefulWidget {
  const ButtonPropsDemo({super.key});

  @override
  State<ButtonPropsDemo> createState() => _ButtonPropsDemoState();
}

class _ButtonPropsDemoState extends State<ButtonPropsDemo> {
  double _tint = .5;
  double _height = 48;
  bool _iconEnd = false;
  bool _elastic = true;
  bool _disabled = false;
  bool _tinted = false;
  int _activations = 0;
  final _composition = GlobalKey();
  double _sceneHeight = 416;
  bool _measurementQueued = false;
  bool? _stageDark;
  Widget? _discBackground;
  Widget? _pageBackground;

  void _measureScene() {
    if (_measurementQueued) return;
    _measurementQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementQueued = false;
      if (!mounted) return;
      final height = _composition.currentContext?.size?.height;
      if (height != null &&
          height.isFinite &&
          (height - _sceneHeight).abs() > .5) {
        setState(() => _sceneHeight = height);
      }
    });
  }

  void _activate({double? tint}) => setState(() {
    _activations++;
    if (tint != null) _tint = tint;
  });

  Future<void> _showSettings() async {
    await showDropletDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final colors = CatalogAppearance.of(context);
          void update(VoidCallback change) {
            setState(change);
            setDialogState(() {});
          }

          return DropletAlertDialog(
            title: const Text('Props settings'),
            // DropletAlertDialog measures intrinsic width; the real button
            // and slider contain LayoutBuilder. Give this scroll view an
            // actual responsive width without fixing its height/text scale.
            content: SizedBox(
              width: math.min(
                400.0,
                math.max(1.0, MediaQuery.sizeOf(context).width - 96),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropletButton(
                      key: const ValueKey('button-props-configured-add'),
                      onPressed: _disabled
                          ? null
                          : () => update(() => _activations++),
                      semanticLabel: 'Configured Add',
                      material: DropletMaterial(
                        tint:
                            (_tinted
                                    ? DropletPalette.of(context)
                                          .secondaryContainer
                                    : colors.surface)
                                .withValues(alpha: _tint),
                        blurSigma: _tinted ? 3 : 0,
                      ),
                      motion: _elastic
                          ? DropletMotion.elastic
                          : DropletMotion.none,
                      style: DropletButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(100, _height)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!_iconEnd) const ReferenceIcon(CatalogIcons.add),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Text('Add'),
                          ),
                          if (_iconEnd) const ReferenceIcon(CatalogIcons.add),
                        ],
                      ),
                    ),
                    Text('Activations: $_activations'),
                    Text('Tint: ${(_tint * 100).round()}%'),
                    DropletSlider(
                      value: _tint,
                      divisions: 4,
                      onChanged: (value) => update(() => _tint = value),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final height in [32.0, 40.0, 48.0, 64.0])
                          CatalogChoice(
                            key: ValueKey('props-height-${height.round()}'),
                            label: Text('${height.round()}'),
                            selected: _height == height,
                            onSelected: (_) => update(() => _height = height),
                          ),
                      ],
                    ),
                    const Text('Minimum height; native tap target retained.'),
                    Wrap(
                      spacing: 6,
                      children: [
                        CatalogChoice(
                          key: const ValueKey('props-option-Tinted'),
                          label: const Text('Tinted'),
                          selected: _tinted,
                          onSelected: (value) => update(() => _tinted = value),
                        ),
                        CatalogChoice(
                          key: const ValueKey('props-option-End icon'),
                          label: const Text('End icon'),
                          selected: _iconEnd,
                          onSelected: (value) => update(() => _iconEnd = value),
                        ),
                        CatalogChoice(
                          key: const ValueKey('props-option-Elastic'),
                          label: const Text('Elastic'),
                          selected: _elastic,
                          onSelected: (value) => update(() => _elastic = value),
                        ),
                        CatalogChoice(
                          key: const ValueKey('props-option-Disabled'),
                          label: const Text('Disabled'),
                          selected: _disabled,
                          onSelected: (value) =>
                              update(() => _disabled = value),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              DropletDialogAction(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  // Baseline widths are measured at the pinned Geist font and correspond to
  // glass-button.tsx's horizontal padding, font size and icon gap. Keep these
  // specimen widths stable across layouts; Wrap, not a stage height, determines
  // how many lines are needed. Grow the specimen for enlarged system text.
  Widget _button(
    BuildContext context,
    String label,
    double width, {
    double height = 48,
    double fontSize = 15,
    DropletMaterial? material,
    Color? ink,
    IconData? icon,
    bool iconStart = false,
    bool iconOnly = false,
    bool pull = true,
    bool disabled = false,
    BorderSide? side,
    double? tint,
  }) {
    final scale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    final extra = math.max(0.0, scale - 1);
    final target = Size(
      width + (iconOnly ? 0 : width * extra),
      height + fontSize * 1.2 * extra,
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final glyph = ReferenceIcon(icon, size: 18);
    final button = DropletButton(
      key: ValueKey('button-props-$label'),
      onPressed: disabled ? null : () => _activate(tint: tint),
      semanticLabel: iconOnly ? label : null,
      material: material,
      pull: pull,
      style: DropletButtonStyle(
        fixedSize: WidgetStatePropertyAll(target),
        minimumSize: const WidgetStatePropertyAll(Size.zero),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Geist',
            fontWeight: FontWeight.w600,
            fontSize: fontSize,
            height: 1.2,
            letterSpacing: 0,
          ),
        ),
        foregroundColor: ink == null
            ? null
            : WidgetStateProperty.resolveWith(
                (states) => ink.withValues(
                  alpha: states.contains(WidgetState.disabled) ? .4 : 1,
                ),
              ),
        side: side == null ? null : WidgetStatePropertyAll(side),
      ),
      child: iconOnly
          ? glyph
          : icon == null
          ? text
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (iconStart) ...[glyph, const SizedBox(width: 8)],
                Flexible(child: text),
                if (!iconStart) ...[const SizedBox(width: 8), glyph],
              ],
            ),
    );
    // DropletButton paints the size of its native TextButton. Padding that
    // button internally would also enlarge the glass. Keep the pinned 32/40
    // bodies and extend the native input region outside them instead. Both
    // already share a wrap run with a specimen at least 48px tall.
    return height < 48
        ? MergeSemantics(
            key: ValueKey('button-props-hit-$label'),
            child: ButtonHitTarget(child: button),
          )
        : button;
  }

  Widget _row(
    BuildContext context,
    String prop,
    bool horizontal,
    List<Widget> buttons,
  ) {
    final dark = CatalogAppearance.of(context).isDark;
    final textStyle = TextStyle(
      fontFamily: 'Geist Mono',
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 16 / 12,
      letterSpacing: 0,
      color: dark ? const Color(0xFFA1A1A1) : const Color(0xFF525252),
    );
    final labelHeight = MediaQuery.textScalerOf(context).scale(12) * 16 / 12;
    final materialRow = prop == 'material';
    Widget settings({required bool iconOnly}) => MergeSemantics(
      key: const ValueKey('button-props-settings'),
      child: DropletTooltip(
        label: 'Props settings',
        announce: false,
        child: DropletActionTarget(
          onPressed: _showSettings,
          style: DropletButtonStyle(
            textStyle: WidgetStatePropertyAll(textStyle),
            foregroundColor: WidgetStatePropertyAll(textStyle.color),
            alignment: iconOnly ? Alignment.center : Alignment.centerLeft,
            minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          child: iconOnly
              ? const ReferenceIcon(
                  CatalogIcons.tune,
                  size: 18,
                  semanticLabel: 'Props settings',
                )
              : Text(
                  prop,
                  semanticsLabel: 'Props settings',
                  style: textStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
        ),
      ),
    );
    final label = SizedBox(
      width: 80,
      height: materialRow && horizontal
          ? math.max(48.0, labelHeight)
          : labelHeight,
      child: materialRow && horizontal
          ? settings(iconOnly: false)
          : Text(
              prop,
              style: textStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              semanticsLabel: prop == 'tint'
                  ? 'Tint: ${(_tint * 100).round()}%'
                  : null,
            ),
    );
    final controls = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: buttons,
    );
    final rowKey = ValueKey('button-props-row-$prop');
    if (horizontal) {
      return Row(
        key: rowKey,
        children: [
          label,
          const SizedBox(width: 24),
          Expanded(child: controls),
        ],
      );
    }
    final compact = Column(
      key: rowKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [label, const SizedBox(height: 12), controls],
    );
    if (prop != 'tint') return compact;
    // Preserve all of the pinned wrap width. The 48px optional editor target
    // sits in the 40px gap + the blank trailing end of the next label line.
    // It can neither push Share onto a new line nor cover a glass button.
    return Stack(
      children: [
        Padding(padding: const EdgeInsets.only(top: 40), child: compact),
        PositionedDirectional(
          top: 0,
          end: 0,
          width: 48,
          height: 48,
          child: settings(iconOnly: true),
        ),
      ],
    );
  }

  Widget _tintButton(BuildContext context, double tint) {
    final dark = CatalogAppearance.of(context).isDark;
    final label = tint == 0 || tint == 1 ? tint.toInt().toString() : '$tint';
    final extra = math.max(
      0.0,
      MediaQuery.textScalerOf(context).scale(15) / 15 - 1,
    );
    // The 64px disc is absolutely positioned behind a 48px button in the
    // original. Give the scene the full disc to sample while retaining the
    // button's layout footprint; its eight-pixel overhang is intentional.
    final width = 80 + 80 * extra;
    final height = 48 + 18 * extra;
    final sceneHeight = math.max(64.0, height);
    return SizedBox(
      width: width,
      height: height,
      child: OverflowBox(
        minWidth: width,
        maxWidth: width,
        minHeight: sceneHeight,
        maxHeight: sceneHeight,
        child: DropletScene(
          maxPixels: 64000,
          background: _discBackground!,
          child: Center(
            child: _button(
              context,
              label,
              80,
              material: DropletMaterial(
                tint: (dark ? CatalogAppearance.black : CatalogAppearance.white)
                    .withValues(alpha: tint),
              ),
              tint: tint,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    if (_stageDark != dark) {
      _stageDark = dark;
      _pageBackground = ColoredBox(
        color: dark ? const Color(0xff121315) : const Color(0xffececee),
      );
      _discBackground = ColoredBox(
        color: dark ? const Color(0xFF121315) : const Color(0xFFECECEE),
        child: const Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xFFFF6B35),
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: 64),
          ),
        ),
      );
    }
    const white = CatalogAppearance.white;
    // Tailwind 4.3.3's pinned palette, converted from OKLCH to sRGB.
    const green = DropletMaterial.tinted(Color(0xFF009966));
    _measureScene();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 576),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal =
              MediaQuery.sizeOf(context).width >= 640 &&
              constraints.maxWidth >= 320;
          final rows = [
            _row(context, 'material', horizontal, [
              _button(context, 'Clear', 88.671875),
              _button(
                context,
                'Save',
                83.5625,
                material: const DropletMaterial.tinted(Color(0xFF155DFC)),
                ink: white,
              ),
              _button(
                context,
                'Delete',
                95.390625,
                material: const DropletMaterial.tinted(Color(0xFFEC003F)),
                ink: white,
              ),
              _button(
                context,
                'Share',
                92.078125,
                material: const DropletMaterial.tinted(white),
                ink: const Color(0xFF171717),
                side: const BorderSide(color: Color(0x26000000)),
              ),
            ]),
            _row(context, 'tint', horizontal, [
              for (final tint in [0.0, .25, .5, .75, 1.0])
                _tintButton(context, tint),
            ]),
            _row(context, 'size', horizontal, [
              _button(
                context,
                'sm',
                50.65625,
                height: 32,
                fontSize: 13,
                material: green,
                ink: white,
              ),
              _button(
                context,
                'md',
                61.015625,
                height: 40,
                fontSize: 14,
                material: green,
                ink: white,
              ),
              _button(context, 'lg', 61.640625, material: green, ink: white),
              _button(
                context,
                'xl',
                79.84375,
                height: 64,
                fontSize: 18,
                material: green,
                ink: white,
              ),
            ]),
            _row(context, 'icon', horizontal, [
              _button(
                context,
                'Back',
                112.84375,
                icon: CatalogIcons.chevron_left,
                iconStart: true,
              ),
              _button(
                context,
                'Next',
                108.140625,
                icon: CatalogIcons.arrow_forward,
                material: const DropletMaterial.tinted(Color(0xFF7F22FE)),
                ink: white,
              ),
              _button(
                context,
                'Add',
                48,
                icon: CatalogIcons.add,
                iconOnly: true,
                material: const DropletMaterial.tinted(Color(0xFFFE9A00)),
                ink: const Color(0xFF0A0A0A),
                disabled: _disabled,
              ),
            ]),
            _row(context, 'pull', horizontal, [
              _button(
                context,
                'Hold and drag',
                148.03125,
                material: DropletMaterial.tinted(
                  dark ? white : const Color(0xFF171717),
                ),
                ink: dark ? const Color(0xFF171717) : white,
              ),
              _button(context, 'Stays put', 118.359375, pull: false),
            ]),
          ];
          return Semantics(
            key: const ValueKey('button-props-activations'),
            container: true,
            explicitChildNodes: true,
            liveRegion: true,
            label: 'Activations: $_activations',
            child: SizedBox(
              width: constraints.maxWidth,
              height: _sceneHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -24,
                    bottom: -24,
                    child: DropletScene(
                      background: _pageBackground!,
                      child: OverflowBox(
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: SizedBox(
                          width: constraints.maxWidth,
                          child: Column(
                            key: _composition,
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < rows.length; i++) ...[
                                if (i != 0 && (horizontal || i != 1))
                                  const SizedBox(height: 40),
                                rows[i],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
