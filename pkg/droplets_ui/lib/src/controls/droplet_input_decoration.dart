import 'package:flutter/widgets.dart';

/// Field content. Supporting text lives outside the optical capsule.
@immutable
class DropletInputDecoration {
  const DropletInputDecoration({
    this.label,
    this.labelText,
    this.labelStyle,
    this.hint,
    this.hintText,
    this.hintStyle,
    this.hintMaxLines,
    this.helper,
    this.helperText,
    this.helperStyle,
    this.helperMaxLines,
    this.error,
    this.errorText,
    this.errorStyle,
    this.errorMaxLines,
    this.prefix,
    this.prefixText,
    this.suffix,
    this.suffixText,
    this.leading,
    this.trailing,
    this.counter,
    this.counterText,
    this.counterStyle,
    this.enabled = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  }) : assert(label == null || labelText == null),
       assert(hint == null || hintText == null),
       assert(error == null || errorText == null),
       assert(helper == null || helperText == null),
       assert(prefix == null || prefixText == null),
       assert(suffix == null || suffixText == null);
  final Widget? label,
      hint,
      helper,
      error,
      prefix,
      suffix,
      leading,
      trailing,
      counter;
  final String? labelText,
      hintText,
      helperText,
      errorText,
      prefixText,
      suffixText,
      counterText;
  final TextStyle? labelStyle, hintStyle, helperStyle, errorStyle, counterStyle;
  final int? hintMaxLines, helperMaxLines, errorMaxLines;
  final EdgeInsetsGeometry padding;
  final bool enabled;
}
