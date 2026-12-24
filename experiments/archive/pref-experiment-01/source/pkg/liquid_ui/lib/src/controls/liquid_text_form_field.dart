import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_source.dart';
import 'liquid_input_feedback.dart' show LiquidInputErrorPill;
import 'liquid_input_shell.dart';

/// Real FormField registration, validation, saving, reset and text editing
/// over a glass background. Supply either controller or initialValue.
class LiquidTextFormField extends StatefulWidget {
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
    this.shape = const StadiumBorder(),
    this.clearable = true,
    this.clearLabel = 'Clear',
    this.source,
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
  final bool clearable;
  final String clearLabel;
  final LiquidImageSource? source;

  @override
  State<LiquidTextFormField> createState() => _LiquidTextFormFieldState();
}

class _LiquidTextFormFieldState extends State<LiquidTextFormField> {
  final _internalKey = GlobalKey<FormFieldState<String>>();
  final _rejections = ValueNotifier<int>(0);
  String? _lastError;
  bool _queued = false;

  GlobalKey<FormFieldState<String>> get _fieldKey =>
      widget.fieldKey ?? _internalKey;

  String? _validate(String? value) {
    final error = widget.validator?.call(value);
    // Repeated explicit Form.validate calls should replay the feedback.
    // Autovalidation during layout must not re-trigger on every rebuild.
    if (error != null &&
        (error != _lastError ||
            SchedulerBinding.instance.schedulerPhase !=
                SchedulerPhase.persistentCallbacks)) {
      _rejectAfterFrame();
    }
    _lastError = error;
    return error;
  }

  void _rejectAfterFrame() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (mounted) _rejections.value++;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _rejections.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LiquidInputShell(
    material: widget.material,
    shape: widget.shape,
    source: widget.source,
    clearable: widget.clearable,
    clearLabel: widget.clearLabel,
    enabled: widget.enabled ?? widget.decoration?.enabled ?? true,
    readOnly: widget.readOnly,
    invalid:
        widget.forceErrorText != null ||
        widget.decoration?.errorText != null ||
        widget.decoration?.error != null,
    rejections: _rejections,
    onClear: () {
      // TextFormField owns its internal controller and its reset baseline.
      // Programmatic clearing must still register a real form change.
      final field = _fieldKey.currentState;
      if (field != null && field.value != '') field.didChange('');
      widget.onChanged?.call('');
    },
    child: TextFormField(
      key: _fieldKey,
      controller: widget.controller,
      initialValue: widget.initialValue,
      focusNode: widget.focusNode,
      decoration: liquidInputDecoration(
        widget.decoration,
        rejections: _rejections,
      ),
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      onSaved: widget.onSaved,
      validator: widget.validator == null ? null : _validate,
      errorBuilder: (context, message) => LiquidInputErrorPill(
        message,
        rejections: _rejections,
        style: widget.decoration?.errorStyle,
        maxLines: widget.decoration?.errorMaxLines,
      ),
      autovalidateMode: widget.autovalidateMode,
      forceErrorText: widget.forceErrorText,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      inputFormatters: widget.inputFormatters,
      obscureText: widget.obscureText,
      readOnly: widget.readOnly,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      maxLength: widget.maxLength,
      style: widget.style,
    ),
  );
}
