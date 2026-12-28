import 'package:droplets_ui/widgets.dart' show DropletInputDecoration;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_app_bar.dart';
import 'package:droplets_ui/src/controls/droplet_navigation_bar.dart';
import 'package:droplets_ui/src/controls/droplet_radio.dart';
import 'package:droplets_ui/src/controls/droplet_range_slider.dart';
import 'package:droplets_ui/src/controls/droplet_tab_bar.dart';
import 'package:droplets_ui/src/controls/droplet_text_form_field.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    );

void main() {
  testWidgets('range slider owns two native thumbs with RTL and callbacks', (
    tester,
  ) async {
    final calls = <DropletRangeValues>[];
    final starts = <DropletRangeValues>[];
    final ends = <DropletRangeValues>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: DropletRangeSlider(
              values: const DropletRangeValues(2, 8),
              max: 10,
              divisions: 10,
              labels: const DropletRangeLabels('2', '8'),
              onChanged: calls.add,
              onChangeStart: starts.add,
              onChangeEnd: ends.add,
              semanticFormatterCallback: (v) => '${v.round()} units',
            ),
          ),
          direction: TextDirection.rtl,
        ),
      );
      final target = find.byType(DropletRangeSlider);
      final rect = tester.getRect(target);
      await tester.tapAt(rect.centerRight - const Offset(10, 0));
      expect(calls.last.start, lessThan(2));
      expect(calls.last.end, 8);
      expect(starts, isNotEmpty);
      expect(ends, isNotEmpty);
      expect(
        tester.widget<DropletRangeSlider>(target).values,
        const DropletRangeValues(2, 8),
      );
      await tester.pump();
      final beforeKeys = calls.length;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(calls.length, greaterThan(beforeKeys));
      expect(calls.last.start, greaterThan(2));
      final count = calls.length;
      await tester.pumpWidget(
        _host(
          DropletRangeSlider(
            values: const DropletRangeValues(2, 8),
            max: 10,
            onChanged: null,
          ),
        ),
      );
      await tester.tap(target);
      expect(calls.length, count);
      expect(tester.widget<DropletRangeSlider>(target).onChanged, isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('radio participates in native group traversal and selection', (
    tester,
  ) async {
    final first = FocusNode();
    final second = FocusNode();
    final calls = <String?>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(
          RadioGroup<String>(
            groupValue: 'a',
            onChanged: calls.add,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropletRadio<String>(
                  value: 'a',
                  focusNode: first,
                  semanticLabel: 'First option',
                  toggleable: true,
                ),
                DropletRadio<String>(
                  value: 'b',
                  focusNode: second,
                  semanticLabel: 'Second option',
                ),
                const DropletRadio<String>(
                  value: 'c',
                  enabled: false,
                  semanticLabel: 'Disabled option',
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('First option'), findsOneWidget);
      final radios = find.byType(RawRadio<String>);
      await tester.tap(radios.at(1));
      await tester.tap(radios.at(1));
      expect(calls, ['b', 'b']);
      await tester.tap(radios.at(2));
      expect(calls.length, 2);
      await tester.tap(radios.first);
      expect(calls.last, isNull);
      first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(second.hasFocus, isTrue);
      expect(calls.last, 'b');
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      second.dispose();
    }
  });

  testWidgets('tab bar drives shared controller and app bar preferred size', (
    tester,
  ) async {
    final calls = <int>[];
    final bar = DropletTabBar(
      tabs: const [Text('First'), Text('Second')],
      onTap: calls.add,
    );
    final appBar = DropletAppBar(
      title: const Text('Trips'),
      bottom: bar,
      toolbarHeight: 64,
    );
    expect(appBar.preferredSize.height, 64 + bar.preferredSize.height);
    expect(bar.preferredSize.height, 48);
    await tester.pumpWidget(
      MaterialApp(
        home: DropletTabs(
          length: 2,
          child: Scaffold(
            appBar: appBar,
            body: const DropletTabView(
              children: [
                Center(child: Text('Page one')),
                Center(child: Text('Page two')),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Page one'), findsOneWidget);
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(calls, [1]);
    expect(find.text('Page two'), findsOneWidget);
    final controller = DropletTabs.of(
      tester.element(find.byType(DropletTabBar)),
    );
    expect(controller.index, 1);
  });

  testWidgets(
    'scrollable RTL tabs follow swipes and preserve external selection',
    (tester) async {
      final controller = DropletTabController(length: 5)..animateTo(4);
      final calls = <int>[];
      Widget host() => _host(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SizedBox(
            width: 220,
            height: 220,
            child: Column(
              children: [
                DropletTabBar.secondary(
                  controller: controller,
                  isScrollable: true,
                  indicatorSize: DropletTabIndicatorSize.label,
                  tabs: [for (var i = 0; i < 5; i++) Text('Section $i')],
                  onTap: calls.add,
                ),
                Expanded(
                  child: DropletTabView(
                    controller: controller,
                    children: [
                      for (var i = 0; i < 5; i++)
                        Center(child: Text('Details $i')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        direction: TextDirection.rtl,
      );
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('Details 4'), findsOneWidget);
      expect(find.text('Section 4').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(DropletTabView), const Offset(-190, 0));
      await tester.pumpAndSettle();
      expect(controller.index, 3);
      expect(calls, isEmpty);
      await tester.ensureVisible(find.text('Section 4'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Section 4'));
      await tester.pump();
      expect(calls, [4]);
      expect(find.text('Details 4'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      controller.animateTo(1);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('Details 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets('navigation destinations retain controlled state and RTL', (
    tester,
  ) async {
    final calls = <int>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: DropletNavigationBar(
                destinations: const [
                  DropletDestination(icon: Icon(Icons.home), label: 'Home'),
                  DropletDestination(icon: Icon(Icons.search), label: 'Search'),
                  DropletDestination(
                    icon: Icon(Icons.lock),
                    label: 'Locked',
                    enabled: false,
                  ),
                ],
                selectedIndex: 0,
                onDestinationSelected: calls.add,
                animationDuration: Duration.zero,
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getCenter(find.text('Home')).dx,
        greaterThan(tester.getCenter(find.text('Search')).dx),
      );
      await tester.tap(find.text('Search'));
      await tester.tap(find.text('Search'));
      await tester.tap(find.text('Locked'));
      expect(calls, [1, 1]);
      expect(
        tester
            .widget<DropletNavigationBar>(find.byType(DropletNavigationBar))
            .selectedIndex,
        0,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('text form field validates, saves, resets and submits', (
    tester,
  ) async {
    final form = GlobalKey<FormState>();
    final field = GlobalKey<FormFieldState<String>>();
    final saved = <String?>[];
    final submitted = <String>[];
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 300,
          child: Form(
            key: form,
            child: DropletTextFormField(
              fieldKey: field,
              initialValue: '12',
              decoration: const DropletInputDecoration(labelText: 'Code'),
              validator: (value) =>
                  value!.length == 3 ? null : 'Three digits required',
              onSaved: saved.add,
              onFieldSubmitted: submitted.add,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ),
        ),
      ),
    );
    expect(form.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Three digits required'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '12a3');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(submitted, ['123']);
    expect(form.currentState!.validate(), isTrue);
    form.currentState!.save();
    expect(saved, ['123']);
    expect(field.currentState!.value, '123');
    form.currentState!.reset();
    await tester.pump();
    expect(field.currentState!.value, '12');
  });
}
