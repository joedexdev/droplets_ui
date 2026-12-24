import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/optical_page_demo.dart';

/// Pinned glass-sweep-basic: a simulated 600ms payment and real local
/// Gather/Sweep over two painted grid pages. No payment or route navigation.
class SweepBasicDemo extends StatelessWidget {
  const SweepBasicDemo({super.key});

  @override
  Widget build(BuildContext context) => const OpticalPageDemo(
    kind: OpticalPageKind.payment,
    from: PageWaveFrom.center,
    width: 576,
    height: 352,
    compact: true,
    work: Duration(milliseconds: 600),
    palette: [
      Color(0xFF009646),
      Color(0xFF35BA00),
      Color(0xFF8CEB5A),
      Color(0xFFC4FF78),
    ],
  );
}
