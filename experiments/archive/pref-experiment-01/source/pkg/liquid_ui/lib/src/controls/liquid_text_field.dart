import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_source.dart';
import 'liquid_input_shell.dart';

/// Glass-backed native text editing. Controllers, selection, IME, focus,
/// input formatters and submission use the normal Flutter TextField.
class LiquidTextField extends StatelessWidget {
  const LiquidTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration = const InputDecoration(),
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.inputFormatters,
    this.style,
    this.enableInteractiveSelection,
    this.material,
    this.shape = const StadiumBorder(),
    this.clearable = true,
    this.clearLabel = 'Clear',
    this.source,
    this.rejections,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final InputDecoration? decoration;
  final ValueChanged<String>? onChanged, onSubmitted;
  final VoidCallback? onEditingComplete;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool obscureText, readOnly, autofocus;
  final bool? enabled, enableInteractiveSelection;
  final int? maxLines, minLines, maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle? style;
  final LiquidMaterial? material;
  final ShapeBorder shape;
  final bool clearable;
  final String clearLabel;

  /// Optional source mapped to the full editor body (excluding helper/error
  /// and counter rows). A surrounding LiquidScene supplies it otherwise.
  final LiquidImageSource? source;

  /// Optional trigger notified on repeated invalid submits to replay the
  /// horizontal shake and floating error pill animation.
  final Listenable? rejections;

  @override
  Widget build(BuildContext context) => LiquidInputShell(
    material: material,
    shape: shape,
    clearable: clearable,
    clearLabel: clearLabel,
    source: source,
    enabled: enabled ?? decoration?.enabled ?? true,
    readOnly: readOnly,
    invalid: decoration?.errorText != null || decoration?.error != null,
    rejections: rejections,
    onClear: () => onChanged?.call(''),
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      decoration: liquidInputDecoration(decoration, rejections: rejections),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onEditingComplete: onEditingComplete,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      obscureText: obscureText,
      readOnly: readOnly,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      style: style,
      enableInteractiveSelection: enableInteractiveSelection,
    ),
  );
}
