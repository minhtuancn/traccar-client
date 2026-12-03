import 'package:flutter/material.dart';

/// A protected navigator may be disposed rather than popped when a grant
/// expires. Complete pending dialog futures as cancellations in that case.
/// This avoids retaining a waiting authentication operation indefinitely.
Future<T?> showOwnedDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final navigator = Navigator.of(context);
  return navigator.push<T>(_OwnedDialogRoute<T>(
    context: context,
    builder: builder,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
  ));
}

class _OwnedDialogRoute<T> extends DialogRoute<T> {
  _OwnedDialogRoute({
    required super.context,
    required super.builder,
    super.themes,
  });

  bool _completed = false;

  @override
  void didComplete(T? result) {
    if (_completed) return;
    _completed = true;
    super.didComplete(result);
  }

  @override
  void dispose() {
    if (!_completed) didComplete(null);
    super.dispose();
  }
}
