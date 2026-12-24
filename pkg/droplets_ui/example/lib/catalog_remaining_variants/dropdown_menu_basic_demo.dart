import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_dropdown_menu.dart';

/// Pinned example: glass-dropdown-menu-basic.
class DropdownMenuBasicDemo extends StatelessWidget {
  const DropdownMenuBasicDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ReferenceDropdownMenu(stretch: false);
}
