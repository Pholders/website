import 'package:flutter/material.dart';

/// [showDialog] for a dialog that types into [controllers]: they are disposed
/// once the dialog has finished closing, not as soon as it returns.
///
/// Disposing them straight after `await showDialog(...)` looks tidy, but the
/// dialog is still animating out then, and its fields read their controllers
/// on those last frames: "A TextEditingController was used after being
/// disposed".
Future<T?> showDialogThenDispose<T>({
  required BuildContext context,
  required Iterable<ChangeNotifier> controllers,
  required WidgetBuilder builder,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<T>(
    context: context,
    builder: builder,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
  );
  final result = await navigator.push(route);
  // Completes when the route is disposed, after its closing animation.
  await route.completed;
  for (final controller in controllers) {
    controller.dispose();
  }
  return result;
}
