import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-action-button-reset. Actual Future success and
/// rejection, automatic reset, and native retry; no optical neck or label warp.
class ActionButtonResetDemo extends StatefulWidget {
  const ActionButtonResetDemo({super.key});

  @override
  State<ActionButtonResetDemo> createState() => _ActionButtonResetDemoState();
}

class _ActionButtonResetDemoState extends State<ActionButtonResetDemo> {
  int _errors = 0;
  bool _offline = true;
  int _reset = 0;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          LiquidActionButton(
            material: const LiquidMaterial.tinted(Color(0xAF174EA6)),
            icon: const Icon(Icons.add),
            pending: const Text('Adding'),
            success: const Text('Added'),
            resetAfter: const Duration(milliseconds: 2400),
            onPressed: () =>
                Future<void>.delayed(const Duration(milliseconds: 900)),
            child: const Text('Add to cart'),
          ),
          LiquidActionButton(
            resetKey: _reset,
            material: const LiquidMaterial.tinted(Color(0xAF9E2340)),
            pending: const Text('Sending'),
            success: const Text('Sent'),
            error: const Text('Not sent, retry'),
            onPressed: () async {
              final offline = _offline;
              await Future<void>.delayed(const Duration(milliseconds: 900));
              if (offline) throw StateError('Offline');
            },
            onError: (_, _) {
              if (mounted) setState(() => _errors++);
            },
            child: const Text('Send'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FilterChip(
        label: const Text('Simulate offline'),
        selected: _offline,
        onSelected: (value) => setState(() {
          _offline = value;
          _reset++;
        }),
      ),
      Semantics(liveRegion: true, child: Text('Reported errors: $_errors')),
      const Text('Local request only.'),
    ],
  );
}
