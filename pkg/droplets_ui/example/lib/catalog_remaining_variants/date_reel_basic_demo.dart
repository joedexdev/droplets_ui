import '../catalog_appearance.dart';

import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-date-reel-basic: controlled date and time presets.
/// Cylindrical reels glide to the caller-controlled value, one after another.
class DateReelBasicDemo extends StatefulWidget {
  const DateReelBasicDemo({super.key});
  @override
  State<DateReelBasicDemo> createState() => _DateReelBasicDemoState();
}

class _DateReelBasicDemoState extends State<DateReelBasicDemo> {
  late final _today = DateTime.now();
  late DateTime _selected = _at(1);
  bool _hasSelection = false;
  final _composition = GlobalKey();
  double _contentHeight = 26 * 16;
  bool _measureQueued = false;

  // The reference reserves 26rem, but an accessibility-sized or narrower
  // composition must grow when its actual wheels and wrapped presets need it.
  // The optical scene needs a bounded height, so measure the same live
  // composition (never a duplicate preview) after layout.
  void _measure() {
    if (_measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (!mounted) return;
      final height = _composition.currentContext?.size?.height;
      if (height != null && height.isFinite) {
        final needed = math.max(26 * 16.0, height);
        if ((needed - _contentHeight).abs() > .5) {
          setState(() => _contentHeight = needed);
        }
      }
    });
  }

  DateTime _at(int days, [int hour = 9]) =>
      DateTime(_today.year, _today.month, _today.day + days, hour);

  void _select(DateTime value) => setState(() {
    _selected = value;
    _hasSelection = true;
  });

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final requested = locale.toString();
    final formatLocale = DateFormat.localeExists(requested)
        ? requested
        : DateFormat.localeExists(locale.languageCode)
        ? locale.languageCode
        : 'en_US';
    final timeFormat = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.Hm(formatLocale)
        : DateFormat.jm(formatLocale);
    final dark = CatalogAppearance.of(context).isDark;
    const small = DropletButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 32)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Geist',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final tinted = small.copyWith(
      foregroundColor: const WidgetStatePropertyAll(CatalogAppearance.white),
    );
    _measure();
    return ReferenceButtonStage(
      grid: false,
      height: math.max(26 * 16.0, _contentHeight),
      child: OverflowBox(
        minHeight: 0,
        maxHeight: double.infinity,
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) {
            _measure();
            return false;
          },
          child: SizeChangedLayoutNotifier(
            child: Column(
              key: _composition,
              mainAxisSize: MainAxisSize.min,
              children: [
                DropletDateReel(
                  value: _selected,
                  onChanged: _select,
                  semanticsLabel: 'Send at',
                  minimumDate: DateTime(_today.year - 100),
                  maximumDate: DateTime(_today.year + 20, 12, 31, 23, 55),
                  minuteInterval: 5,
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    DropletButton(
                      material: const DropletMaterial.tinted(Color(0xFFFF6900)),
                      style: tinted,
                      onPressed: () {
                        final now = DateTime.now();
                        _select(
                          DateTime(
                            now.year,
                            now.month,
                            now.day,
                            (now.hour + 1).clamp(0, 23).toInt(),
                          ),
                        );
                      },
                      child: const Text('In an hour'),
                    ),
                    DropletButton(
                      style: small,
                      onPressed: () => _select(_at(1)),
                      child: const Text('Tomorrow, 9:00'),
                    ),
                    DropletButton(
                      material: const DropletMaterial.tinted(Color(0xFF9810FA)),
                      style: tinted,
                      onPressed: () => _select(_at(8 - _today.weekday)),
                      child: const Text('Monday, 9:00'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Semantics(
                  liveRegion: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 20),
                    child: Text(
                      _hasSelection
                          ? '${DateFormat.yMMMMEEEEd(formatLocale).format(_selected)} · ${timeFormat.format(_selected)}'
                          : '',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: dark
                            ? const Color(0xFFA3A3A3)
                            : const Color(0xFF737373),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
