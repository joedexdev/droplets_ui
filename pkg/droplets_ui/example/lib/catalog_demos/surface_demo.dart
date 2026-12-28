import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class SurfaceDemo extends StatefulWidget {
  const SurfaceDemo({super.key});
  @override
  State<SurfaceDemo> createState() => _SurfaceState();
}

class _SurfaceState extends State<SurfaceDemo> {
  int index = 0;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        colors: [Color(0xFF162C6A), Color(0xFF15AAAC), Color(0xFFF3C65D)],
        stops: [0, .48, .55],
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: DropletButton(
        material: [
          DropletMaterial.clear,
          DropletMaterial.frosted,
          DropletMaterial.hybrid,
        ][index],
        onPressed: () => setState(() => index = (index + 1) % 3),
        child: Text(const ['Clear', 'Frosted', 'Hybrid'][index]),
      ),
    ),
  );
}
