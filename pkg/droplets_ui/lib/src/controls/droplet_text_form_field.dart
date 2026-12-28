import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import 'droplet_input_decoration.dart';
import 'droplet_text_field.dart';

/// Real FormField registration, validation, saving, reset and text editing
/// over a glass background. Supply either controller or initialValue.
class DropletTextFormField extends StatefulWidget {
  const DropletTextFormField({
    super.key,
    this.fieldKey,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.decoration = const DropletInputDecoration(),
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
  final DropletInputDecoration? decoration;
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
  final DropletMaterial? material;
  final ShapeBorder shape;
  final bool clearable;
  final String clearLabel;
  final DropletImageSource? source;

  @override
  State<DropletTextFormField> createState() => _DropletTextFormFieldState();
}

class _DropletTextFormFieldState extends State<DropletTextFormField> {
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

  late TextEditingController _controller;
  late String _baseline;
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ?? TextEditingController(text: widget.initialValue);
    _baseline = _controller.text;
    _controller.addListener(_syncValue);
  }

  @override
  void didUpdateWidget(DropletTextFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _controller.removeListener(_syncValue);
      final last = _controller.value;
      if (oldWidget.controller == null) _controller.dispose();
      _controller = widget.controller ?? TextEditingController.fromValue(last);
      _baseline = _controller.text;
      _controller.addListener(_syncValue);
    } else if (widget.controller == null &&
        oldWidget.initialValue != widget.initialValue) {
      _baseline = widget.initialValue ?? '';
    }
  }

  void _syncValue() {
    final field = _fieldKey.currentState;
    if (!_resetting && field != null && field.value != _controller.text) {
      field.didChange(_controller.text);
    }
  }

  void _reset() {
    _resetting = true;
    try {
      _controller.value = TextEditingValue(text: _baseline);
    } finally {
      _resetting = false;
    }
    widget.onChanged?.call(_baseline);
  }

  @override
  void dispose() {
    _controller.removeListener(_syncValue);
    if (widget.controller == null) _controller.dispose();
    _rejections.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _EditingField(
    controller: _controller,
    key: _fieldKey,
    initialValue: _baseline,
    onSaved: widget.onSaved,
    onReset: _reset,
    enabled: widget.enabled ?? widget.decoration?.enabled ?? true,
    validator: widget.validator == null ? null : _validate,
    autovalidateMode: widget.autovalidateMode,
    forceErrorText: widget.forceErrorText,
    builder: (field) => DropletTextField(
      controller: _controller,
      focusNode: widget.focusNode,
      decoration: widget.decoration,
      validationError: field.errorText,
      material: widget.material,
      shape: widget.shape,
      source: widget.source,
      clearable: widget.clearable,
      clearLabel: widget.clearLabel,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      rejections: _rejections,
      onChanged: widget.onChanged,
      onSubmitted: widget.onFieldSubmitted,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      inputFormatters: widget.inputFormatters,
      obscureText: widget.obscureText,
      autofocus: widget.autofocus,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      maxLength: widget.maxLength,
      style: widget.style,
    ),
  );
}

// Replacing a controller changes the source of truth during build.
// Use setValue here so adoption never dispatches a user edit to Form.
class _EditingField extends FormField<String> {
  const _EditingField({
    required super.key,
    required this.controller,
    required super.initialValue,
    required super.onSaved,
    required super.onReset,
    required super.enabled,
    required super.validator,
    required super.autovalidateMode,
    required super.forceErrorText,
    required super.builder,
  });
  final TextEditingController controller;

  @override
  FormFieldState<String> createState() => _EditingFieldState();
}

class _EditingFieldState extends FormFieldState<String> {
  @override
  void didUpdateWidget(_EditingField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = (widget as _EditingField).controller;
    if (oldWidget.controller != controller) setValue(controller.text);
  }

  @override
  void didChange(String? value) {
    super.didChange(value);
    final controller = (widget as _EditingField).controller;
    if (controller.text != (value ?? '')) controller.text = value ?? '';
  }
}
