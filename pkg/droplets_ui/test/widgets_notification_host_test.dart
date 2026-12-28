import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_snack_bar.dart';
import 'package:droplets_ui/src/controls/droplet_toast.dart';

Widget app(Widget page) => WidgetsApp(
  color: const Color(0xff171717),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (_, child) => DropletNotificationHost(child: child!),
  home: page,
);

void main() {
  testWidgets(
    'persistent notices survive route changes; pending close is isolated',
    (tester) async {
      late BuildContext source;
      var shown = 0;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              source = context;
              return const Text('Page one');
            },
          ),
        ),
      );
      final first = DropletSnackBar(
        content: const Text('Keep me'),
        persist: true,
        onVisible: () => shown++,
      ).show(source);
      final waiting = const DropletToast(title: Text('Skip me')).show(source);
      final last = const DropletSnackBar(
        content: Text('Auto timeout'),
        duration: Duration(milliseconds: 150),
      ).show(source);
      await tester.pumpAndSettle();
      expect(shown, 1);
      waiting.close();
      expect(await waiting.closed, DropletSnackBarClosedReason.hide);
      Navigator.of(source).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Text('Page two'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Page two'), findsOneWidget);
      expect(find.text('Keep me'), findsOneWidget);
      expect(find.text('Skip me'), findsNothing);
      first.close();
      await tester.pumpAndSettle();
      expect(await first.closed, DropletSnackBarClosedReason.hide);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(await last.closed, DropletSnackBarClosedReason.timeout);
      expect(shown, 1);
    },
  );

  testWidgets('swipe and host disposal resolve the right handles', (
    tester,
  ) async {
    late BuildContext source;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) {
            source = context;
            return const Text('Page');
          },
        ),
      ),
    );
    final first = const DropletSnackBar(
      content: Text('Swipe'),
      persist: true,
      dismissDirection: DismissDirection.horizontal,
    ).show(source);
    final second = const DropletSnackBar(
      content: Text('Current'),
      persist: true,
    ).show(source);
    final third = const DropletToast(
      title: Text('Waiting'),
      persist: true,
    ).show(source);
    await tester.pumpAndSettle();
    await tester.drag(find.text('Swipe'), const Offset(700, 0));
    await tester.pumpAndSettle();
    expect(await first.closed, DropletSnackBarClosedReason.swipe);
    expect(find.text('Current'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(await second.closed, DropletSnackBarClosedReason.remove);
    expect(await third.closed, DropletSnackBarClosedReason.remove);
  });
}
