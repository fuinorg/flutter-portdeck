/// An address, the text of a link from one portlet to another.
library;

import '../check/names.dart';

/// Such as `order:4711?section=payments`. The portal reads the [kind] alone; the rest is for the portlet that opens it.
class Address {
  const Address._(this.kind, this.what, this.place);

  /// Null if [text] is no address.
  static Address? tryParse(String text) {
    final colon = text.indexOf(':');
    if (colon < 0) return null;
    final kind = text.substring(0, colon), rest = text.substring(colon + 1);
    final mark = rest.indexOf('?');
    final what = mark < 0 ? rest : rest.substring(0, mark);
    if (!kindName.hasMatch(kind) || what.isEmpty) return null;
    return Address._(kind, what, mark < 0 ? '' : rest.substring(mark + 1));
  }

  static const inWords = 'an address, such as "order:4711"';

  /// `order`: decides which portlet opens it.
  final String kind;

  /// `4711`: what to show.
  final String what;

  /// `section=payments`: the place on the page; empty for its beginning.
  final String place;

  @override
  String toString() => place.isEmpty ? '$kind:$what' : '$kind:$what?$place';

  @override
  bool operator ==(Object other) => other is Address && other.toString() == toString();

  @override
  int get hashCode => toString().hashCode;
}
