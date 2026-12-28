import 'package:flutter/foundation.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned select-only example with a disabled item and a real scene source.
class SelectBasicDemo extends StatefulWidget {
  const SelectBasicDemo({super.key});

  @override
  State<SelectBasicDemo> createState() => _SelectBasicDemoState();
}

class _SelectBasicDemoState extends State<SelectBasicDemo> {
  String? _selected;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ReferenceButtonStage(
        // Pinned h-96 composition (glass-select-basic.tsx:29).
        height: 24 * 16,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 256),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Delivery',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
              // material_ui excludes the read-only TextField's semantics on web
              // so the native expanded button is not exposed as an editable
              // field. Restore its name and current value without replacing its
              // native expand/collapse actions or focus.
              Semantics(
                container: kIsWeb,
                label: kIsWeb ? 'Delivery' : null,
                value: kIsWeb ? (_selected ?? 'Choose a speed') : null,
                child: DropletDropdownMenu<String>(
                  expandedInsets: EdgeInsets.zero,
                  selectOnly: true,
                  hintText: 'Choose a speed',
                  dropdownMenuEntries: const [
                    DropletDropdownMenuEntry(
                      value: 'Standard',
                      label: 'Standard',
                    ),
                    DropletDropdownMenuEntry(
                      value: 'Express',
                      label: 'Express',
                    ),
                    DropletDropdownMenuEntry(
                      value: 'Same day',
                      label: 'Same day',
                    ),
                    DropletDropdownMenuEntry(
                      value: 'Pickup',
                      label: 'Pickup (closed today)',
                      enabled: false,
                    ),
                  ],
                  onSelected: (value) => setState(() => _selected = value),
                ),
              ),
            ],
          ),
        ),
      ),
      if (_selected != null)
        Positioned(
          bottom: 0,
          left: 0,
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Selected: $_selected',
            child: const SizedBox.square(dimension: 1),
          ),
        ),
    ],
  );
}
