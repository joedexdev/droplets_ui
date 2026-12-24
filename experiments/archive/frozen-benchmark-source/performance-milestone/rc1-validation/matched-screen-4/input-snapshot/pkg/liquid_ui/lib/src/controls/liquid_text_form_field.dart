import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Real FormField registration, validation, saving, reset and text editing
/// over a glass background. Supply either controller or initialValue.
class LiquidTextFormField extends StatelessWidget {
  const LiquidTextFormField({
    super.key,
    this.fieldKey,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.decoration = const InputDecoration(),
    this.onChanged,
    this.onFieldSubmitted,
    this.onSaved,
    this.validator,
    this.autovalidateMode,
    this.forceErrorText,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.style,
    this.material,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
  }) : assert(controller == null || initialValue == null);

  final GlobalKey<FormFieldState<String>>? fieldKey;
  final TextEditingController? controller;
  final String? initialValue, forceErrorText;
  final FocusNode? focusNode;
  final InputDecoration? decoration;
  final ValueChanged<String>? onChanged, onFieldSubmitted;
  final FormFieldSetter<String>? onSaved;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText, readOnly, autofocus;
  final bool? enabled;
  final int? maxLines, minLines, maxLength;
  final TextStyle? style;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) => LiquidControlSurface(
    material: material,
    shape: shape,
    child: TextFormField(
      key: fieldKey,
      controller: controller,
      initialValue: initialValue,
      focusNode: focusNode,
      decoration: decoration?.copyWith(
        border:
            decoration!.border ??
            const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
      ),
      onChanged: onChanged,
      onFieldSubmitted: onFieldSubmitted,
      onSaved: onSaved,
      validator: validator,
      autovalidateMode: autovalidateMode,
      forceErrorText: forceErrorText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      obscureText: obscureText,
      readOnly: readOnly,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      style: style,
    ),
  );
}
