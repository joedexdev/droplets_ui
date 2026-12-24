import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class GroupDemo extends StatefulWidget {
  const GroupDemo({super.key});
  @override
  State<GroupDemo> createState() => _GroupDemoState();
}

class _GroupDemoState extends State<GroupDemo> {
  String action = 'Choose an action';
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidButtonGroup(
        semanticLabel: 'Message actions',
        children: [
          for (final (name, icon) in [
            ('Archive', Icons.archive_outlined),
            ('Reply', Icons.reply),
            ('Snooze', Icons.schedule),
          ])
            LiquidButtonGroupItem(
              onPressed: () => setState(() => action = name),
              semanticLabel: name,
              child: Icon(icon),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Text(action),
    ],
  );
}
