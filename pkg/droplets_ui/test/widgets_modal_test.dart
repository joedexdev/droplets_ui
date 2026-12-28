import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/widgets.dart';

void main() {
  testWidgets(
    'localized Widgets-only modal retains typed action, command shortcut and route scope',
    (tester) async {
      int? result;
      final results = <int?>[];
      ModalRoute<int>? active;
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xff111111),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
          home: DropletOverlayLabels(
            dismiss: 'Fermer',
            child: Builder(
              builder: (context) => Center(
                child: DropletActionTarget(
                  onPressed: () async {
                    result = await showDropletDialog<int>(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) {
                        active = ModalRoute.of<int>(context);
                        return DropletAlertDialog(
                          title: const Text('Détails'),
                          scrollable: true,
                          content: const SizedBox(
                            height: 900,
                            child: Text('Contenu'),
                          ),
                          actions: [
                            DropletDialogAction(
                              autofocus: true,
                              onPressed: () => Navigator.of(context).pop(7),
                              child: const Text('OK'),
                            ),
                          ],
                        );
                      },
                    );
                    results.add(result);
                  },
                  child: const Text('Ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      expect(active!.barrierLabel, 'Fermer');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(results, [7]);
      await tester.tap(find.text('Ouvrir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 85));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.period);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(results, [7, null]);
    },
  );
}
