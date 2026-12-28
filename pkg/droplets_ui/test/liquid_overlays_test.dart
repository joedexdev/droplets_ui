import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_bottom_sheet.dart';
import 'package:droplets_ui/src/controls/droplet_dialog.dart';
import 'package:droplets_ui/src/controls/droplet_search_bar.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:droplets_ui/src/theme/droplet_theme.dart';
import 'package:material_ui/material_ui.dart';

const _theme = DropletThemeData(
  material: DropletMaterial.solid(Colors.blueGrey),
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(
    body: DropletTheme(
      data: _theme,
      child: Center(child: child),
    ),
  ),
);

void main() {
  testWidgets(
    'typed alert route captures theme and prevents barrier dismissal',
    (tester) async {
      int? result;
      bool completed = false;
      DropletThemeData? captured;
      ModalRoute<int>? route;
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDropletDialog<int>(
                    context: context,
                    barrierDismissible: false,
                    barrierLabel: 'Confirmation barrier',
                    routeSettings: const RouteSettings(name: '/confirm'),
                    requestFocus: true,
                    animationStyle: AnimationStyle.noAnimation,
                    builder: (context) {
                      captured = DropletTheme.of(context);
                      route = ModalRoute.of<int>(context);
                      return DropletAlertDialog(
                        title: const Text('Confirm change'),
                        semanticLabel: 'Confirmation',
                        content: const Text('Keep this change?'),
                        actions: [
                          TextButton(
                            focusNode: focus,
                            autofocus: true,
                            onPressed: () => Navigator.pop<int>(context, 42),
                            child: const Text('Confirm'),
                          ),
                        ],
                      );
                    },
                  );
                  completed = true;
                },
                child: const Text('Open alert'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open alert'));
        await tester.pumpAndSettle();
        expect(captured, _theme);
        expect(route!.settings.name, '/confirm');
        expect(route!.barrierDismissible, isFalse);
        expect(route!.barrierLabel, 'Confirmation barrier');
        expect(focus.hasFocus, isTrue);
        expect(find.byType(DropletSurface), findsOneWidget);
        final surface = tester.getRect(find.byType(DropletSurface));
        expect(surface.contains(const Offset(5, 5)), isFalse);
        expect(find.text('Confirm change'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(completed, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(completed, isTrue);
        expect(result, 42);
        expect(find.byType(DropletAlertDialog), findsNothing);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
      }
    },
  );

  testWidgets('ordinary dialog uses caller navigator and dismisses to null', (
    tester,
  ) async {
    String? result = 'pending';
    final innerNavigator = GlobalKey<NavigatorState>();
    NavigatorState? routeNavigator;
    await tester.pumpWidget(
      MaterialApp(
        home: Navigator(
          key: innerNavigator,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              body: DropletTheme(
                data: _theme,
                child: Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () async {
                        result = await showDropletDialog<String>(
                          context: context,
                          useRootNavigator: false,
                          animationStyle: AnimationStyle.noAnimation,
                          builder: (context) {
                            routeNavigator = Navigator.of(context);
                            return const DropletDialog(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text('Local dialog'),
                              ),
                            );
                          },
                        );
                      },
                      child: const Text('Open local'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open local'));
    await tester.pumpAndSettle();
    expect(routeNavigator, same(innerNavigator.currentState));
    expect(find.text('Local dialog'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(DropletDialog), findsNothing);
  });

  testWidgets('modal sheet preserves typed result, focus and route options', (
    tester,
  ) async {
    String? result;
    bool completed = false;
    DropletThemeData? captured;
    DropletSheetRoute<String>? route;
    final focus = FocusNode();
    try {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDropletModalBottomSheet<String>(
                  context: context,
                  isDismissible: false,
                  enableDrag: false,
                  showDragHandle: false,
                  isScrollControlled: true,
                  useSafeArea: true,
                  requestFocus: true,
                  barrierLabel: 'Sheet barrier',
                  routeSettings: const RouteSettings(name: '/sheet'),
                  sheetAnimationStyle: AnimationStyle.noAnimation,
                  builder: (context) {
                    captured = DropletTheme.of(context);
                    route = ModalRoute.of<String>(
                      context,
                    ) as DropletSheetRoute<String>;
                    return SizedBox(
                      height: 200,
                      child: Center(
                        child: TextButton(
                          focusNode: focus,
                          autofocus: true,
                          onPressed: () =>
                              Navigator.pop<String>(context, 'saved'),
                          child: const Text('Save sheet'),
                        ),
                      ),
                    );
                  },
                );
                completed = true;
              },
              child: const Text('Open sheet'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();
      expect(captured, _theme);
      expect(route!.settings.name, '/sheet');
      expect(route!.barrierDismissible, isFalse);
      expect(route!.enableDrag, isFalse);
      expect(route!.isScrollControlled, isTrue);
      expect(route!.useSafeArea, isTrue);
      expect(route!.barrierLabel, 'Sheet barrier');
      expect(focus.hasFocus, isTrue);
      expect(find.byType(DropletBottomSheet), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(DropletBottomSheet), const Offset(0, 150));
      await tester.pumpAndSettle();
      expect(completed, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result, 'saved');
      expect(completed, isTrue);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
    }
  });

  testWidgets('drag sheet honors height limit and borrows external animation', (
    tester,
  ) async {
    final animation = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 120),
    );
    var closed = false;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              await showDropletModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                transitionAnimationController: animation,
                scrollControlDisabledMaxHeightRatio: .5,
                builder: (_) =>
                    const SizedBox(height: 600, child: Text('Details')),
              );
              closed = true;
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(DropletBottomSheet);
    expect(tester.getSize(sheet).height, 300);
    await tester.timedDragFrom(
      tester.getCenter(sheet),
      const Offset(0, 55),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(animation.value, 1);
    expect(closed, isFalse);
    await tester.dragFrom(tester.getCenter(sheet), const Offset(0, 210));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(sheet, findsNothing);
    animation.value = .5;
    animation.dispose();
  });

  testWidgets('dismissible sheet returns null on native barrier tap', (
    tester,
  ) async {
    bool? result = true;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDropletModalBottomSheet<bool>(
                context: context,
                sheetAnimationStyle: AnimationStyle.noAnimation,
                builder: (_) => const SizedBox(
                  height: 160,
                  child: Center(child: Text('Dismissible sheet')),
                ),
              );
            },
            child: const Text('Show sheet'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Dismissible sheet'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(DropletBottomSheet), findsNothing);
  });

  testWidgets('search bar retains native text editing and submission', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    final changes = <String>[];
    final submitted = <String>[];
    try {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: DropletSearchBar(
              controller: controller,
              focusNode: focus,
              hintText: 'Search trips',
              leading: const Icon(Icons.search),
              textInputAction: TextInputAction.search,
              onChanged: changes.add,
              onSubmitted: submitted.add,
            ),
          ),
        ),
      );
      expect(find.text('Search trips'), findsOneWidget);
      final target = find.byType(EditableText);
      await tester.enterText(target, 'Dahab');
      expect(controller.text, 'Dahab');
      expect(changes, ['Dahab']);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      expect(submitted, ['Dahab']);
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: DropletSearchBar(controller: controller, enabled: false),
          ),
        ),
      );
      expect(
        tester.widget<DropletSearchBar>(find.byType(DropletSearchBar)).enabled,
        isFalse,
      );
      expect(controller.text, 'Dahab');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      controller.dispose();
    }
  });
}
