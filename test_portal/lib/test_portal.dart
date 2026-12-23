/// Runs one portlet alone: a button for each message the portal can send, and a record of all that is said.
///
/// A team takes this package under `dev_dependencies` and starts its portlet with it, for example in `tool/try.dart`:
///
/// ```dart
/// void main() => runTestPortal(BuiltInPortlet(description: ..., start: startOrders));
/// ```
///
/// Without `uses-material-design: true` in the `pubspec.yaml` of that app, the icons of the portlet are boxes.
library;

export 'src/session.dart' show Entry, Session, Side;
export 'src/view.dart' show TestPortal, runTestPortal;
