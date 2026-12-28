import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-input-basic: glass capsule with external
/// stacked label, horizontal field shake on every invalid submit, and floating
/// backdrop-blurred error pill that never shifts layout.
class InputBasicDemo extends StatefulWidget {
  const InputBasicDemo({super.key});
  @override
  State<InputBasicDemo> createState() => _InputBasicDemoState();
}

class _InputBasicDemoState extends State<InputBasicDemo> {
  final _focus = FocusNode();
  final _controller = TextEditingController();
  final _rejections = _RejectionTrigger();
  String? _error;
  bool _subscribed = false;

  void _submit() {
    final email = _controller.text.trim();
    final error = email.isEmpty
        ? 'Enter your email address.'
        : RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
        ? null
        : 'Enter a valid email address.';
    setState(() {
      _error = error;
      _subscribed = error == null;
    });
    if (error != null) {
      _rejections.fire();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    _rejections.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final appearance = CatalogAppearance.of(context);
    final blue = dark ? const Color(0xEF0A84FF) : const Color(0xEF007AFF);
    return ReferenceButtonStage(
      // The source composition has a 24rem grid, not a height tied to the
      // validation state (glass-input-basic.tsx:50).
      height: 24 * 16,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow =
                MediaQuery.sizeOf(context).width < 640 ||
                constraints.maxWidth < 360;
            final field = Stack(
              clipBehavior: Clip.none,
              children: [
                const PositionedDirectional(
                  start: 16,
                  top: -8,
                  child: FractionalTranslation(
                    translation: Offset(0, -1),
                    child: ExcludeSemantics(
                      child: Text(
                        'Email',
                        style: TextStyle(
                          fontSize: 14,
                          height: 20 / 14,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  label: 'Email',
                  child: DropletEditableText(
                    clearable: false,
                    rejections: _rejections,
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      19,
                      14,
                      16,
                      14,
                    ),
                    leading: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: CustomPaint(
                        size: const Size.square(18),
                        painter: _Envelope(
                          appearance.foreground.withValues(alpha: .55),
                        ),
                      ),
                    ),
                    hint: Text(
                      'you@example.com',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 16,
                        height: 1.25,
                        letterSpacing: 0,
                        color: appearance.foreground.withValues(alpha: .45),
                      ),
                    ),
                    editor: EditableText(
                      controller: _controller,
                      focusNode: _focus,
                      selectionControls: DropletSelectionControls.instance,
                      contextMenuBuilder: DropletSelectionControls.menu,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      cursorColor: blue,
                      backgroundCursorColor: appearance.secondaryInk,
                      selectionColor: blue.withValues(alpha: .25),
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 16,
                        height: 1.25,
                        letterSpacing: 0,
                        color: appearance.foreground,
                      ),
                      onChanged: (_) {
                        if (_error != null || _subscribed) {
                          setState(() {
                            _error = null;
                            _subscribed = false;
                          });
                        }
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                ),
                // Zero-height floating error pill below the glass capsule
                // (matching upstream GlassInputError top-full mt-2).
                if (_error != null)
                  Positioned(
                    bottom: -8,
                    left: 0,
                    right: 0,
                    child: FractionalTranslation(
                      translation: const Offset(0, 1),
                      child: IgnorePointer(
                        child: DropletInputErrorPill(
                          _error!,
                          rejections: _rejections,
                          onDismissed: () => setState(() => _error = null),
                        ),
                      ),
                    ),
                  ),
              ],
            );
            final button = DropletButton(
              onPressed: _submit,
              material: DropletMaterial.tinted(blue),
              style: const DropletButtonStyle(
                foregroundColor: WidgetStatePropertyAll(
                  CatalogAppearance.white,
                ),
                minimumSize: WidgetStatePropertyAll(Size(0, 48)),
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 24),
                ),
                textStyle: WidgetStatePropertyAll(
                  TextStyle(
                    fontSize: 16,
                    height: 1.25,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              child: Text(_subscribed ? 'Subscribed' : 'Subscribe'),
            );
            return narrow
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      field,
                      AnimatedPadding(
                        duration: const Duration(milliseconds: 250),
                        curve: const Cubic(0.2, 0.8, 0.2, 1.0),
                        padding: EdgeInsets.only(top: _error != null ? 52 : 8),
                        child: button,
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: 8),
                      button,
                    ],
                  );
          },
        ),
      ),
    );
  }
}

class _RejectionTrigger extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _Envelope extends CustomPainter {
  const _Envelope(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1.5, 2.75, 15, 12.5),
        const Radius.circular(3.5),
      ),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(2, 5)
        ..quadraticBezierTo(9, 11, 16, 5),
      stroke,
    );
  }

  @override
  bool shouldRepaint(_Envelope oldDelegate) => oldDelegate.color != color;
}
