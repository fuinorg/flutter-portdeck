/// What a portlet has open and would lose.
library;

import '../message/message.dart';

/// To be implemented by a portlet with input that can be saved. The portal asks before it shows another page of the portlet, and
/// before the app closes. It shows all that is open in one place, and the person decides.
abstract class Unsaved {
  /// Each open entry in words, such as "Order 4711 is not saved". None if nothing would be lost.
  List<String> open(LeaveReason reason);

  /// Saves all that is open. If it throws, the app stays and shows the error in words.
  Future<void> save();

  /// Gives up all that is open.
  Future<void> discard();
}
