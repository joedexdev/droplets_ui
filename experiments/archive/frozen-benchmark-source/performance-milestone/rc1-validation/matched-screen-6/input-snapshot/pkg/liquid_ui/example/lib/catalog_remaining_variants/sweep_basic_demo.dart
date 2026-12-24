import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-sweep-basic: simulated payment and radial reveal.
/// This controlled band is the non-distorting fallback, not page Gather/Sweep optics.
class SweepBasicDemo extends StatefulWidget {
  const SweepBasicDemo({super.key});
  @override
  State<SweepBasicDemo> createState() => _SweepBasicDemoState();
}

class _SweepBasicDemoState extends State<SweepBasicDemo>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  int _order = 0;
  bool _busy = false, _paid = false;

  Future<void> _pay() async {
    if (_busy || _paid) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    if (MediaQuery.of(context).disableAnimations) {
      _animation.value = 1;
    } else {
      try {
        await _animation.forward().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _paid = true;
      });
    }
  }

  void _reset() {
    _animation.value = 0;
    setState(() {
      _paid = false;
      _order++;
    });
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          width: 300,
          height: 114,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Center(
                  child: Text(
                    r'$48.00',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
              ),
              LiquidSweepTransition(
                animation: _animation,
                from: .center,
                colors: const [
                  Color(0xFF009646),
                  Color(0xFF35BA00),
                  Color(0xFF8CEB5A),
                  Color(0xFFC4FF78),
                ],
                child: const ColoredBox(
                  color: Color(0xFF154F30),
                  child: Center(
                    child: Text(
                      'Paid',
                      style: TextStyle(color: Colors.white, fontSize: 28),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      LiquidActionButton(
        resetKey: _order,
        icon: const Icon(Icons.arrow_upward),
        pending: const Text('Paying'),
        success: const Text('Paid'),
        onPressed: _paid ? null : _pay,
        child: const Text('Pay now'),
      ),
      if (_paid)
        TextButton(onPressed: _reset, child: const Text('Back to the order'))
      else
        const Text('Two tickets, Friday at 20:00'),
      const Text('Simulated payment · local non-distorting band fallback.'),
    ],
  );
}
