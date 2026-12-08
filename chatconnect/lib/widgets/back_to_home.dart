import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Goes back a page, or to Home when there is no page to go back to (the
/// page was opened with `go`, e.g. by Kai or a notification).
void goBackOrHome(BuildContext context) =>
    context.canPop() ? context.pop() : context.go('/dashboard');

/// Makes the phone's back button on [child] go Home when there is no page
/// to go back to, instead of doing nothing or closing the app.
class BackToHome extends StatelessWidget {
  const BackToHome({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) context.go('/dashboard');
    },
    child: child,
  );
}
