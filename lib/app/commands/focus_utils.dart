import 'package:flutter/widgets.dart';

/// Whether a text field currently has keyboard focus (single-key shortcuts
/// such as `j` must leave typing alone).
bool textFieldFocused() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  return ctx.widget is EditableText ||
      ctx.findAncestorWidgetOfExactType<EditableText>() != null;
}
