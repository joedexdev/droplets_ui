import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const ConsumerApp());

// All types are native framework or ordinary public liquidglass_ui types.
// No example imports, advanced entry point, scene, GPU or initialization.
const EdgeInsets consumerInset = .all(8);
const LiquidButtonStyle consumerStyle = .new(
  shape: WidgetStatePropertyAll(StadiumBorder()),
  padding: WidgetStatePropertyAll(consumerInset),
);
const LiquidSurface ordinarySurface = LiquidSurface(
  material: .clear,
  quality: .auto,
  padding: consumerInset,
  child: Text('Ordinary content'),
);
const LiquidSurface qualifiedSurface = LiquidSurface(
  material: LiquidMaterial.frosted,
  quality: LiquidQuality.high,
  child: Text('Qualified content'),
);
const LiquidButton disabledButton = LiquidButton(
  onPressed: null,
  motion: LiquidMotion.none,
  child: Text('Unavailable'),
);

class ConsumerApp extends StatelessWidget {
  const ConsumerApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const MaterialApp(home: LiquidTabs(length: 2, child: ConsumerHome()));
}

class ConsumerHome extends StatefulWidget {
  const ConsumerHome({super.key});

  @override
  State<ConsumerHome> createState() => _ConsumerHomeState();
}

class _ConsumerHomeState extends State<ConsumerHome> {
  bool enabled = false;
  double volume = .2;
  String? plan = 'basic';
  Set<String> selection = {'day'};
  int saves = 0;
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const PreferredSizeWidget tabs = LiquidTabBar(
      tabs: [Text('Controls'), Text('Other')],
    );
    final PreferredSizeWidget bar = LiquidAppBar(
      title: const Text('Clean consumer'),
      bottom: tabs,
      toolbarHeight: 64,
    );
    void save() => setState(() => saves++);
    void setEnabled(bool value) => setState(() => enabled = value);
    void setVolume(double value) => setState(() => volume = value);
    void setPlan(String? value) => setState(() => plan = value);
    void setSelection(Set<String> value) => setState(() => selection = value);
    return Scaffold(
      appBar: bar,
      body: LiquidTabView(
        children: [
          SingleChildScrollView(
            padding: consumerInset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ordinarySurface,
                qualifiedSurface,
                LiquidFilledButton(
                  key: const Key('save'),
                  material: .tinted(Colors.blue),
                  motion: .elastic,
                  style: consumerStyle,
                  onPressed: save,
                  child: Text('Saved: $saves'),
                ),
                disabledButton,
                Center(
                  child: LiquidSwitch(
                    key: const Key('switch'),
                    value: enabled,
                    onChanged: setEnabled,
                    semanticLabel: 'Enable',
                  ),
                ),
                LiquidSlider(
                  value: volume,
                  onChanged: setVolume,
                  divisions: 10,
                  label: volume.toStringAsFixed(1),
                ),
                RadioGroup<String>(
                  groupValue: plan,
                  onChanged: setPlan,
                  child: const Row(
                    mainAxisSize: .min,
                    children: [
                      LiquidRadio<String>(
                        value: 'basic',
                        semanticLabel: 'Basic',
                      ),
                      LiquidRadio<String>(value: 'pro', semanticLabel: 'Pro'),
                    ],
                  ),
                ),
                LiquidSegmentedButton<String>(
                  segments: const [
                    LiquidButtonSegment(value: 'day', label: Text('Day')),
                    LiquidButtonSegment(value: 'week', label: Text('Week')),
                  ],
                  selected: selection,
                  onSelectionChanged: setSelection,
                ),
                Form(
                  key: form,
                  child: LiquidTextFormField(
                    controller: controller,
                    decoration: const LiquidInputDecoration(labelText: 'Name'),
                    validator: (value) =>
                        value == null || value.isEmpty ? 'Required' : null,
                  ),
                ),
                LiquidOutlinedButton(
                  onPressed: () => form.currentState!.validate(),
                  child: const Text('Validate'),
                ),
              ],
            ),
          ),
          const Center(child: Text('Second native tab')),
        ],
      ),
    );
  }
}

/// Ordinary Cupertino routing, with an explicit native Material boundary
/// for the controls backed by Material. No Liquid-specific app wrapper.
class CupertinoConsumerApp extends StatelessWidget {
  const CupertinoConsumerApp({super.key});

  @override
  Widget build(BuildContext context) => cupertino.CupertinoApp(
    // Material-backed widgets may query MaterialLocalizations. Supply the
    // standard English delegate, not a custom compatibility layer.
    localizationsDelegates: const [DefaultMaterialLocalizations.delegate],
    home: cupertino.CupertinoPageScaffold(
      navigationBar: const cupertino.CupertinoNavigationBar(
        middle: Text('Cupertino consumer'),
      ),
      child: SafeArea(
        child: Theme(
          data: ThemeData.light(),
          child: const Material(child: _CupertinoControls()),
        ),
      ),
    ),
  );
}

class _CupertinoControls extends StatefulWidget {
  const _CupertinoControls();

  @override
  State<_CupertinoControls> createState() => _CupertinoControlsState();
}

class _CupertinoControlsState extends State<_CupertinoControls> {
  String? selected = 'one';
  int count = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: .min,
      children: [
        LiquidSlidingSegmentedControl<String>(
          groupValue: selected,
          onValueChanged: (value) => setState(() => selected = value),
          motion: .none,
          children: const {'one': Text('One'), 'two': Text('Two')},
        ),
        LiquidButton(
          onPressed: () => setState(() => count++),
          child: Text('Cupertino action: $count'),
        ),
        Text('Selected: $selected'),
        cupertino.CupertinoButton(
          onPressed: () => Navigator.of(context).push<void>(
            cupertino.CupertinoPageRoute<void>(
              builder: (_) => const cupertino.CupertinoPageScaffold(
                child: Center(
                  child: LiquidSurface(child: Text('Cupertino route')),
                ),
              ),
            ),
          ),
          child: const Text('Open route'),
        ),
      ],
    ),
  );
}
