import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class DropdownDemo extends StatefulWidget {
  const DropdownDemo({super.key});
  @override
  State<DropdownDemo> createState() => _DropdownDemoState();
}

class _DropdownDemoState extends State<DropdownDemo> {
  String action = 'No action selected';
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidPopupMenuButton<String>(
        tooltip: 'Options',
        onSelected: (v) => setState(() => action = v),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'Duplicate', child: Text('Duplicate')),
          PopupMenuItem(value: 'Share', child: Text('Share')),
          PopupMenuItem(value: 'Archive', child: Text('Archive')),
        ],
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('Options'),
        ),
      ),
      const SizedBox(height: 12),
      Text(action),
    ],
  );
}
