import 'package:droplets_ui/src/foundation/droplet_page_optics_host.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('nested optical hosts resolve nearest and outermost explicitly', (
    tester,
  ) async {
    final outer = GlobalKey<DropletPageOpticsHostState>();
    final inner = GlobalKey<DropletPageOpticsHostState>();
    late BuildContext child;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DropletPageOpticsHost(
          key: outer,
          enabled: false,
          child: DropletPageOpticsHost(
            key: inner,
            enabled: false,
            child: Builder(
              builder: (context) {
                child = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    expect(DropletPageOpticsHost.of(child), same(inner.currentState));
    expect(
      DropletPageOpticsHost.of(child, root: true),
      same(outer.currentState),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'disabled host preserves asynchronous work/change order without optical frames',
    (tester) async {
      final key = GlobalKey<DropletPageOpticsHostState>();
      late BuildContext origin;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DropletPageOpticsHost(
            key: key,
            enabled: false,
            child: Builder(
              builder: (context) {
                origin = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      final host = key.currentState!;
      final events = <String>[];
      expect(await host.gatherAt(Offset.zero), isFalse);
      expect(
        await host.sweepFrom(
          origin,
          work: () async {
            events.add('work');
          },
          change: () {
            events.add('change');
          },
        ),
        isFalse,
      );
      expect(events, ['work', 'change']);
      expect(host.isGathering, isFalse);
      expect(host.isSweeping, isFalse);
      host.cancelGather();
      host.cancelSweep();
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
