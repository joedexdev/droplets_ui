import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_dropdown_menu.dart';

/// Pinned example: glass-dropdown-menu-stretch.
class DropdownMenuStretchDemo extends StatelessWidget {
  const DropdownMenuStretchDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ReferenceDropdownMenu(stretch: true);
}
