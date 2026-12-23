/// What a portlet and the portal agree on.
///
/// It is plain Dart, so that tools can use it as well. What needs Flutter stands in `portlet.dart`.
library;

export 'src/manifest/address.dart' show Address;
export 'src/manifest/manifest.dart' show Listening, Manifest, Need, Offer, Opening, PortletAction, Start, deadLinks;
export 'src/manifest/menu.dart' show MenuItem;
export 'src/message/event.dart' show Event;
export 'src/message/message.dart';
export 'src/message/notification.dart';
export 'src/theme/look.dart' show Look;
