import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class ActionDemo extends StatefulWidget {
  const ActionDemo({super.key});

  @override
  State<ActionDemo> createState() => _ActionDemoState();
}

class _ActionDemoState extends State<ActionDemo> {
  bool _fail = false;
  int _reset = 0;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidActionButton(
        onPressed: () async {
          final fail = _fail;
          await Future<void>.delayed(const Duration(milliseconds: 600));
          if (fail) throw StateError('Demonstration error');
        },
        resetKey: _reset,
        resetAfter: const Duration(seconds: 2),
        material: .clear,
        icon: const Icon(Icons.cloud_upload_outlined),
        pending: const Text('Uploading'),
        success: const Text('Uploaded'),
        error: const Text('Try again'),
        child: const Text('Upload'),
      ),
      const SizedBox(height: 12),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          const Text('Simulate error'),
          LiquidSwitch(
            value: _fail,
            semanticLabel: 'Simulate upload error',
            onChanged: (value) => setState(() {
              _fail = value;
              _reset++;
            }),
          ),
        ],
      ),
    ],
  );
}
