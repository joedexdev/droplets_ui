import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'dart:async';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned alarm composition. The orange neighbor is the real interactive
/// button in the retained scene background, not a painted rim or image asset.
class SlideToConfirmMirrorDemo extends StatelessWidget {
  const SlideToConfirmMirrorDemo({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 672),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 512;
        final width = constraints.maxWidth;
        return SizedBox(
          width: width,
          // Keep the same native children/state while changing direction.
          child: Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: wide ? width - 320 : width,
                child: _AlarmClock(wide: wide, now: now),
              ),
              SizedBox(width: wide ? 32 : 0, height: wide ? 0 : 32),
              SizedBox(
                width: width.clamp(0.0, 288.0),
                child: const _AlarmActions(),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _AlarmClock extends StatefulWidget {
  const _AlarmClock({required this.wide, required this.now});
  final DateTime Function() now;
  final bool wide;

  @override
  State<_AlarmClock> createState() => _AlarmClockState();
}

class _AlarmClockState extends State<_AlarmClock> with WidgetsBindingObserver {
  Timer? _timer;
  late String _time;
  bool _tickerEnabled = false;

  void _syncClock({bool rebuilding = false}) {
    _timer?.cancel();
    final now = widget.now();
    final next =
        "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";
    if (rebuilding) {
      _time = next;
    } else if (_time != next) {
      setState(() => _time = next);
    }
    final state = WidgetsBinding.instance.lifecycleState;
    if (!_tickerEnabled ||
        (state != null && state != AppLifecycleState.resumed)) {
      return;
    }

    // Timers have millisecond precision. Round up to the next minute and
    // re-read local time after each wakeup so late callbacks cannot drift.
    final delay =
        const Duration(minutes: 1) -
        Duration(seconds: now.second, milliseconds: now.millisecond);
    _timer = Timer(delay, _syncClock);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncClock(rebuilding: true);
  }

  @override
  void didUpdateWidget(_AlarmClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.now != oldWidget.now) _syncClock(rebuilding: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncClock();
    } else {
      _timer?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final caption = dark ? const Color(0xFFA3A3A3) : const Color(0xFF525252);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CatalogIcons.alarm_outlined, size: 20, color: caption),
            const SizedBox(width: 8),
            Flexible(
              child: Text.rich(
                const TextSpan(
                  children: [
                    TextSpan(
                      text: 'Time to ',
                      style: TextStyle(fontWeight: FontWeight.w300),
                    ),
                    TextSpan(
                      text: 'wake up',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                style: TextStyle(fontSize: 18, color: caption, height: 1.55),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _time,
            style: TextStyle(
              color: dark ? CatalogAppearance.white : const Color(0xFF171717),
              fontSize: 72,
              fontWeight: FontWeight.w600,
              height: 1,
              letterSpacing: -1.8,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class _AlarmActions extends StatefulWidget {
  const _AlarmActions();

  @override
  State<_AlarmActions> createState() => _AlarmActionsState();
}

class _AlarmActionsState extends State<_AlarmActions> {
  int _stopConfirmations = 0;
  bool? _backgroundDark;
  Widget? _background;

  Widget _backgroundFor(bool dark) {
    if (_backgroundDark != dark || _background == null) {
      _backgroundDark = dark;
      const orange = Color(0xFFFF6900);
      final stage = dark ? const Color(0xFF121315) : const Color(0xFFECECEE);
      _background = ColoredBox(
        color: stage,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: double.infinity,
            height: 96,
            child: DropletActionTarget(
              onPressed: () {}, // The reference Snooze is a local no-op.
              style: const DropletButtonStyle(
                backgroundColor: WidgetStatePropertyAll(orange),
                foregroundColor: WidgetStatePropertyAll(
                  CatalogAppearance.white,
                ),
                shape: WidgetStatePropertyAll(StadiumBorder()),
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
                textStyle: WidgetStatePropertyAll(
                  TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ),
              child: const Text('Snooze'),
            ),
          ),
        ),
      );
    }
    return _background!;
  }

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final stage = dark ? const Color(0xFF121315) : const Color(0xFFECECEE);
    return SizedBox(
      width: double.infinity,
      height: 204,
      child: DropletScene(
        maxPixels: 600000,
        background: _backgroundFor(dark),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 108,
              child: DropletSlideToConfirm(
                height: 96,
                fill: false,
                mirror: true,
                surfaceColor: stage,
                fillColor: dark
                    ? CatalogAppearance.white
                    : const Color(0xFF171717),
                confirmOnReachEnd: true,
                confirmOnFastFlick: true,
                icon: const _StopMark(),
                onConfirm: () async {
                  setState(() => _stopConfirmations++);
                },
                contentBuilder: (context, state, child) =>
                    switch (state.phase) {
                      DropletActionPhase.completed => const Text('Stopped'),
                      _ => child,
                    },
                resetAfter: const Duration(milliseconds: 2600),
                child: const Text('Slide to stop'),
              ),
            ),
            // The sample alarm can be stopped again after the thumb resets.
            // Retain the actual callback count for assistive technology,
            // independently of the transient success animation.
            Positioned(
              left: 0,
              bottom: 0,
              child: Semantics(
                container: true,
                liveRegion: true,
                label: 'Alarm stop confirmations: $_stopConfirmations',
                child: const SizedBox.square(dimension: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StopMark extends StatelessWidget {
  const _StopMark();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: IconTheme.of(context).color,
      borderRadius: BorderRadius.circular(6),
      boxShadow: [
        for (final shadow in IconTheme.of(context).shadows ?? const <Shadow>[])
          BoxShadow(
            color: shadow.color,
            offset: shadow.offset,
            blurRadius: shadow.blurRadius,
          ),
      ],
    ),
    child: const SizedBox.square(dimension: 28),
  );
}
