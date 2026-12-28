import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const ConsumerApp());

// All types are native framework or ordinary public droplets_ui types.
// No example imports, advanced entry point, scene, GPU or initialization.
const EdgeInsets consumerInset = .all(8);
const DropletButtonStyle consumerStyle = .new(
  shape: WidgetStatePropertyAll(StadiumBorder()),
  padding: WidgetStatePropertyAll(consumerInset),
);
const DropletSurface ordinarySurface = DropletSurface(
  material: .clear,
  quality: .auto,
  padding: consumerInset,
  child: Text('Ordinary content'),
);
const DropletSurface qualifiedSurface = DropletSurface(
  material: DropletMaterial.frosted,
  quality: DropletQuality.high,
  child: Text('Qualified content'),
);
const DropletButton disabledButton = DropletButton(
  onPressed: null,
  motion: DropletMotion.none,
  child: Text('Unavailable'),
);

class ConsumerApp extends StatelessWidget {
  const ConsumerApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const MaterialApp(home: DropletTabs(length: 2, child: ConsumerHome()));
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
    const PreferredSizeWidget tabs = DropletTabBar(
      tabs: [Text('Controls'), Text('Other')],
    );
    final PreferredSizeWidget bar = DropletAppBar(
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
      body: DropletTabView(
        children: [
          SingleChildScrollView(
            padding: consumerInset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ordinarySurface,
                qualifiedSurface,
                DropletFilledButton(
                  key: const Key('save'),
                  material: .tinted(Colors.blue),
                  motion: .elastic,
                  style: consumerStyle,
                  onPressed: save,
                  child: Text('Saved: $saves'),
                ),
                disabledButton,
                Center(
                  child: DropletSwitch(
                    key: const Key('switch'),
                    value: enabled,
                    onChanged: setEnabled,
                    semanticLabel: 'Enable',
                  ),
                ),
                DropletSlider(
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
                      DropletRadio<String>(
                        value: 'basic',
                        semanticLabel: 'Basic',
                      ),
                      DropletRadio<String>(value: 'pro', semanticLabel: 'Pro'),
                    ],
                  ),
                ),
                DropletSegmentedButton<String>(
                  segments: const [
                    DropletButtonSegment(value: 'day', label: Text('Day')),
                    DropletButtonSegment(value: 'week', label: Text('Week')),
                  ],
                  selected: selection,
                  onSelectionChanged: setSelection,
                ),
                Form(
                  key: form,
                  child: DropletTextFormField(
                    controller: controller,
                    decoration: const DropletInputDecoration(labelText: 'Name'),
                    validator: (value) =>
                        value == null || value.isEmpty ? 'Required' : null,
                  ),
                ),
                DropletOutlinedButton(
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
        DropletSlidingSegmentedControl<String>(
          groupValue: selected,
          onValueChanged: (value) => setState(() => selected = value),
          motion: .none,
          children: const {'one': Text('One'), 'two': Text('Two')},
        ),
        DropletButton(
          onPressed: () => setState(() => count++),
          child: Text('Cupertino action: $count'),
        ),
        Text('Selected: $selected'),
        cupertino.CupertinoButton(
          onPressed: () => Navigator.of(context).push<void>(
            cupertino.CupertinoPageRoute<void>(
              builder: (_) => const cupertino.CupertinoPageScaffold(
                child: Center(
                  child: DropletSurface(child: Text('Cupertino route')),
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
