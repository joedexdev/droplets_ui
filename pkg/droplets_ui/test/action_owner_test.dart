import 'dart:async';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(
  DropletActionController? controller,
  Future<void> Function() work,
  VoidCallback complete,
) => WidgetsApp(
  color: const Color(0xff224466),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(
    child: DropletActionButton(
      controller: controller,
      onPressed: work,
      onCompleted: complete,
      child: const Text('Store'),
    ),
  ),
);

void main() {
  testWidgets('omitted resetAfter respects an external controller timer', (
    tester,
  ) async {
    final controller = DropletActionController(
      resetAfter: const Duration(milliseconds: 80),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(controller, () async {}, () {}));
    await tester.tap(find.text('Store'));
    await tester.pump();
    expect(controller.value.isCompleted, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.value.isIdle, isTrue);
  });

  testWidgets(
    'replacing an external controller releases the original listener',
    (tester) async {
      final first = DropletActionController();
      final second = DropletActionController();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final work = Completer<void>();
      var completions = 0;
      Widget app(DropletActionController? controller) =>
          _host(controller, () => work.future, () => completions++);
      await tester.pumpWidget(app(first));
      await tester.tap(find.text('Store'));
      await tester.pump();
      expect(first.isRunning, isTrue);
      await tester.pumpWidget(app(second));
      expect(tester.takeException(), isNull);
      work.complete();
      await tester.pump();
      expect(completions, 0);
      expect(second.value.isIdle, isTrue);
      await tester.pumpWidget(app(null));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(app(first));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      second.reset();
      first.reset();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a discarded form does not deliver late callbacks to its old owner',
    (tester) async {
      final controller = DropletActionController();
      addTearDown(controller.dispose);
      final work = Completer<void>();
      var completions = 0;
      await tester.pumpWidget(
        _host(controller, () => work.future, () => completions++),
      );
      await tester.tap(find.text('Store'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      work.complete();
      await tester.pump();
      expect(completions, 0);
      expect(controller.isRunning, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
