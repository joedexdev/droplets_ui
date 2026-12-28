import 'dart:async';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xff18314f),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(child: SizedBox(width: 280, child: child)),
);

void main() {
  testWidgets('draft locks its siblings, retries and re-arms when edited', (
    tester,
  ) async {
    final events = <String>[];
    var request = Completer<void>();
    await tester.pumpWidget(
      host(
        DropletSettingsCard(
          initialValue: .25,
          onStarted: () => events.add('start'),
          onSave: (level) {
            events.add('save $level');
            return request.future;
          },
          onError: (error, _) => events.add('error $error'),
          onCompleted: () => events.add('complete'),
        ),
      ),
    );
    DropletSlider slider() => tester.widget(find.byType(DropletSlider));
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(slider().onChanged, isNull);
    expect(
      tester
          .widget<DropletPopupMenuButton<double>>(
            find.byType(DropletPopupMenuButton<double>),
          )
          .enabled,
      isFalse,
    );
    request.completeError('network');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(events, ['start', 'save 0.25', 'error network']);
    expect(slider().onChanged, isNotNull);
    request = Completer<void>();
    await tester.tap(find.byType(DropletActionButton));
    await tester.pump();
    request.complete();
    await tester.pump();
    expect(events.last, 'complete');
    expect(events.where((e) => e == 'complete'), hasLength(1));
    slider().onChanged!(.75);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(slider().value, .75);
    expect(find.text('Save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toolbar clamps backwards seeking and delegates playback', (
    tester,
  ) async {
    Duration? target;
    var plays = 0;
    await tester.pumpWidget(
      host(
        DropletMediaToolbar(
          playing: false,
          position: const Duration(seconds: 3),
          onPlayPause: () => plays++,
          onSeek: (value) => target = value,
        ),
      ),
    );
    await tester.tap(find.text('−10'));
    expect(target, Duration.zero);
    await tester.tap(find.text('+10'));
    expect(target, const Duration(seconds: 13));
    await tester.tap(find.text('Play'));
    expect(plays, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout binds the submitted amount to the presented quote', (
    tester,
  ) async {
    num? paid;
    Widget checkout(num amount) => host(
      DropletCheckoutConfirmation(
        amount: amount,
        formatter: (n) => 'USD $n',
        onConfirm: (n) async => paid = n,
      ),
    );
    await tester.pumpWidget(checkout(1250));
    final slide = tester.widget<DropletSlideToConfirm>(
      find.byType(DropletSlideToConfirm),
    );
    await tester.pumpWidget(checkout(1500));
    await slide.onConfirm!();
    expect(paid, 1250);
    final latest = tester.widget<DropletSlideToConfirm>(
      find.byType(DropletSlideToConfirm),
    );
    expect(latest.resetKey, isNot(slide.resetKey));
    await latest.onConfirm!();
    expect(paid, 1500);
  });
}
