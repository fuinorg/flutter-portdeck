import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:portdeck_api/portlet.dart';

import 'definition/definition.dart';
import 'events/events.dart';
import 'loader/loader.dart';
import 'menu/menu_view.dart';
import 'menu/portal_menu.dart';
import 'navigation/alerts.dart';
import 'navigation/browsing.dart';
import 'navigation/history_buttons.dart';
import 'navigation/leaving.dart';
import 'navigation/navigation.dart';
import 'page/page_area.dart';
import 'page/pages.dart';
import 'theme/portal_theme.dart';

/// The parts of a running portal. A host app opens one at its start, after `WidgetsFlutterBinding.ensureInitialized()`.
class PortalCore {
  /// [base] is the folder of `portal.json`, [data] the one where the portal and the portlets keep their data. With [openStart] the first page
  /// opens by itself. [builtIn] are portlets that are part of the app.
  static Future<PortalCore> open({
    required AppDefinition app,
    required Directory base,
    required Directory data,
    List<BuiltInPortlet> builtIn = const [],
    void Function(String)? log,
    bool openStart = true,
  }) async {
    final core = PortalCore.of(
      app,
      await Portlets.open(app: app, base: base, data: data, builtIn: builtIn, log: log),
      data: data,
      log: log,
    );
    try {
      final icon = app.icon == null ? null : base.absolute.uri.resolve(app.icon!).toFilePath();
      await core.portlets.showApp(name: app.name, icon: icon);
    } on NativeFailure catch (failure) {
      (log ?? debugPrint)('The name or the icon of the app is not shown: $failure');
    }
    if (!await _hasIconFont()) {
      (log ?? debugPrint)(
        'All icons are drawn as boxes: the pubspec.yaml of the app needs "uses-material-design: true" under "flutter:"',
      );
    }
    // After the first frame, so that the person sees the menu before a portlet is loaded.
    if (openStart) WidgetsBinding.instance.addPostFrameCallback((_) => core.start());
    return core;
  }

  /// Asked at the start, since neither the build nor Flutter itself says that the font is missing.
  static Future<bool> _hasIconFont() async {
    try {
      return (await rootBundle.loadString('FontManifest.json', cache: false)).contains('MaterialIcons');
    } on FlutterError {
      return false;
    }
  }

  /// For tests: with portlets that were found before, and without opening a page.
  PortalCore.of(this.app, this.portlets, {Directory? data, void Function(String)? log})
    : theme = PortalTheme(app, portlets),
      events = Events(portlets, log: log ?? debugPrint),
      pages = Pages(portlets, app: app) {
    leaving = Leaving(portlets, navigator);
    navigation = Navigation(
      app,
      portlets,
      pages,
      leaving,
      log: log ?? debugPrint,
      lastPage: data == null ? null : File('${data.path}/portal/last_page'),
    );
    Browsing(portlets, pages, navigator, log: log ?? debugPrint);
    Alerts(portlets, navigation, log: log ?? debugPrint);
    menu = PortalMenu(app, portlets, pages, navigation, log: log ?? debugPrint);
    portlets.startWithApp();
  }

  final AppDefinition app;
  final Portlets portlets;
  final PortalTheme theme;
  final Events events;
  final Pages pages;
  final navigator = GlobalKey<NavigatorState>();
  late final Leaving leaving;
  late final Navigation navigation;
  late final PortalMenu menu;

  /// Ends what listens to the system. An app that runs until its end need not call it.
  void dispose() {
    leaving.dispose();
    theme.dispose();
  }

  /// Shows the first page: the last one of the time before, else that of `portal.json`, else the first of the menu.
  void start() => navigation.start(first: menu.firstPage);
}

/// The frame of the app. A host app makes it its only widget.
class Portal extends StatefulWidget {
  const Portal(this.core, {super.key});
  final PortalCore core;

  @override
  State<Portal> createState() => _PortalState();
}

class _PortalState extends State<Portal> {
  static const _menuWidth = 280.0;

  /// A page can be used from this width on. If less is left beside the menu, the menu moves into a drawer.
  static const _pageWidth = 390.0;
  late final _cover = PageCover(widget.core.pages);

  @override
  Widget build(BuildContext context) => PortalLook(
    look: widget.core.theme,
    // The menu must not give way to a card.
    guard: false,
    builder: (context, theme) => MaterialApp(
      title: widget.core.app.name,
      debugShowCheckedModeBanner: false,
      theme: theme,
      navigatorKey: widget.core.navigator,
      navigatorObservers: [_cover],
      home: LayoutBuilder(builder: (context, window) => _frame(window.maxWidth >= _menuWidth + _pageWidth)),
    ),
  );

  Widget _frame(bool wide) {
    final PortalCore(:pages, :portlets, :theme) = widget.core;
    return Scaffold(
      drawer: wide
          ? null
          : Drawer(
              width: _menuWidth,
              child: Builder(builder: _menu),
            ),
      // The drawer would stand behind the page.
      onDrawerChanged: (open) => open ? pages.cover() : pages.uncover(),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: _menuWidth,
              child: Builder(builder: _menu),
            ),
          Expanded(
            child: Column(
              children: [
                TitleLine(
                  pages: pages,
                  leading: [
                    if (!wide)
                      Builder(
                        builder: (context) => IconButton(
                          icon: const Icon(Icons.menu),
                          tooltip: 'Menu',
                          onPressed: Scaffold.of(context).openDrawer,
                        ),
                      ),
                    HistoryButtons(navigation: widget.core.navigation, pages: pages),
                  ],
                ),
                NoticeLine(pages: pages),
                Expanded(
                  child: PageArea(pages: pages, portlets: portlets, theme: theme),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: MenuView(menu: widget.core.menu, onPage: () => Scaffold.of(context).closeDrawer()),
  );
}
