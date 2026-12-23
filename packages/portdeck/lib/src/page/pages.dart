/// Which portlet has the area beside the menu, and what it shows there.
library;

import 'package:flutter/widgets.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../definition/definition.dart';
import '../loader/loader.dart';

/// What the portal knows of the view of one portlet.
class _Page {
  /// Whether a view was asked for, whether it is there, and whether it is seen.
  bool asked = false, hasView = false, seen = false;
  ViewKind kind = ViewKind.page;

  /// Of the page, also while settings or help are shown.
  Address? address;
  String? title;
}

/// Gives the page area to one portlet at a time. A portlet keeps its view when another takes the place, so its page stands as it
/// was left; hidden, it draws nothing.
///
/// The view of a portlet lies above all the portal draws. So the portal hides it while it shows something there itself: its
/// settings, or what [cover] is called for.
class Pages extends ChangeNotifier {
  Pages(this._portlets, {required this.app}) {
    for (final portlet in _portlets.all) {
      final page = _pages[portlet.id] = _Page();
      portlet.messages.listen((message) {
        if (message is! PlaceMessage || page.kind != ViewKind.page) return;
        page.address = message.address;
        page.title = message.title;
        if (_current == portlet) notifyListeners();
      });
      portlet.state.addListener(() {
        if (_current == portlet) notifyListeners();
      });
    }
    _portlets.keyboardMoved = _keyboardMoved;
  }

  final Portlets _portlets;
  final AppDefinition app;
  final _pages = <String, _Page>{};
  Portlet? _current;
  Rect? _area;
  var _covers = 0;
  var _settings = false;
  String? _keyboard;
  String? _notice;

  /// The portlet the area belongs to; null before the first page.
  Portlet? get current => _current;
  _Page? get _page => _pages[_current?.id];

  /// What the portlet shows.
  ViewKind get kind => _page?.kind ?? ViewKind.page;

  /// The address of the page the portlet shows, or showed before its settings or help.
  Address? get address => _page?.address;

  /// The address of the page a portlet shows, or would show if it had the area; null if it has no view yet.
  Address? addressOf(Portlet portlet) {
    final page = _pages[portlet.id]!;
    return page.asked ? page.address : null;
  }

  /// Whether the portal shows its own settings in the area.
  bool get showsSettings => _settings;

  /// Something the person should know about the page, until it is taken away or another page opens.
  String? get notice => _notice;
  set notice(String? notice) {
    _notice = notice;
    notifyListeners();
  }

  String get title {
    if (_settings) return 'Settings';
    final portlet = _current, page = _page;
    if (portlet == null || page == null) return app.name;
    return switch (page.kind) {
      ViewKind.page => page.title ?? portlet.manifest.name,
      ViewKind.settings => '${portlet.manifest.name}: settings',
      ViewKind.help => '${portlet.manifest.name}: help',
    };
  }

  /// Gives the area to [portlet]. Without an [address] its page stands as it was left.
  Future<void> open(Portlet portlet, {Address? address, ViewKind kind = ViewKind.page}) async {
    final page = _pages[portlet.id]!;
    // A link to a place on the page is followed again even if the page is there: the person may have scrolled away.
    final changed = page.kind != kind || (address != null && (address != page.address || address.place.isNotEmpty));
    final before = page.kind;
    _current = portlet;
    _settings = false;
    _notice = null;
    page.kind = kind;
    if (address != null) page.address = address;
    notifyListeners();
    if (page.asked) {
      if (changed) {
        await portlet.send(
          kind == ViewKind.page && before == ViewKind.page
              ? ShowMessage(address: page.address!)
              : ViewMessage(kind: kind, address: kind == ViewKind.page ? page.address : null),
        );
      }
    } else {
      page.asked = true;
      // Without an area yet, as before the first frame of the app, the view gets its place later.
      final then = _area;
      page.asked = page.hasView = page.seen = await portlet.openView(
        kind,
        kind == ViewKind.page ? page.address : null,
        then ?? const Rect.fromLTWH(0, 0, 1, 1),
      );
      if (!page.hasView) return;
      // The window may have been laid out meanwhile.
      if (_area case final now? when now != then) portlet.placeView(now);
      // It may have waited for the start of the portlet, and the person went on.
      if (_isSeen(portlet)) _greet(portlet);
    }
    _apply();
  }

  /// Shows the help of the current portlet, or its page again.
  void toggleHelp() {
    final portlet = _current;
    if (portlet == null) return;
    open(portlet, kind: kind == ViewKind.help && !_settings ? ViewKind.page : ViewKind.help);
  }

  /// Shows the settings of the portal, or what was there before.
  void toggleSettings() {
    _settings = !_settings;
    _apply();
    notifyListeners();
  }

  /// Hides the page while the portal draws in the area. Each call needs one of [uncover].
  void cover() {
    _covers++;
    _apply();
  }

  void uncover() {
    _covers--;
    _apply();
  }

  /// Where the area is, measured from the upper left corner of the window's content.
  set area(Rect area) {
    if (area == _area) return;
    _area = area;
    // The others take their new size when they are shown.
    if (_current case final portlet? when _page!.hasView) portlet.placeView(area);
  }

  bool _isSeen(Portlet portlet) =>
      portlet == _current &&
      !_settings &&
      // One that is part of the app lies below dialogs, as all of the portal does.
      (_covers == 0 || portlet.installed.isBuiltIn);

  /// Shows and hides the views as it should be now.
  void _apply() {
    for (final portlet in _portlets.all) {
      final page = _pages[portlet.id]!;
      final seen = _isSeen(portlet);
      if (!page.hasView || page.seen == seen) continue;
      page.seen = seen;
      if (seen) {
        if (_area case final area?) portlet.placeView(area);
        portlet.showView(shown: true);
        _greet(portlet);
      } else {
        portlet.showView(shown: false);
        portlet.tell(const HiddenMessage());
      }
    }
  }

  /// The view is seen from now on and gets the keyboard, as it had it when it was left.
  void _greet(Portlet portlet) {
    portlet.tell(const ShownMessage());
    portlet.focusView();
    portlet.tell(const FocusMessage(has: true));
  }

  /// Only the side with the keyboard shows a text cursor.
  void _keyboardMoved(String? id) {
    if (_keyboard case final before? when before != id) _portlets[before]?.tell(const FocusMessage(has: false));
    _keyboard = id;
    // Not `unfocus`: that leaves the focus in the view, which then asks for the keyboard again.
    if (id != null) FocusManager.instance.rootScope.requestScopeFocus();
  }
}

/// Hides the page while a dialog or a menu of the portal is open. It belongs to the observers of the portal's navigator.
class PageCover extends NavigatorObserver {
  PageCover(this._pages);
  final Pages _pages;

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) {
    if (route is PopupRoute) _pages.cover();
  }

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) {
    // The page would cut off what is still fading out.
    if (route is PopupRoute) route.completed.then((_) => _pages.uncover());
  }

  @override
  void didRemove(Route<Object?> route, Route<Object?>? previousRoute) {
    if (route is PopupRoute) _pages.uncover();
  }
}
