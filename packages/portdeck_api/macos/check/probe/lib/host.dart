// The Dart code of the app in the check. If a portlet runs it instead of its own, `host` arrives.
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const BasicMessageChannel<String>('portdeck/portal', StringCodec()).send('{"type":"host"}');
}
