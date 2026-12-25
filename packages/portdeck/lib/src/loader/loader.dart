/// Finds portlets, checks whether they fit, and loads them.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show FlutterVersion;
import 'package:portdeck_api/portlet.dart';

import '../definition/definition.dart';
import '../trust/trust.dart';
import 'built_in.dart';
import 'finder.dart';
import 'native.dart';
import 'portlet.dart';
import 'versions.dart';

export 'finder.dart' show InstalledPortlet, LeftOut;
export 'native.dart' show NativeFailure, NativePortlets;
export 'portlet.dart' show Portlet, PortletState;

/// All portlets of the app.
class Portlets {
  Portlets._(this._app, this._side, this.all, this.leftOut, this.builtIn, this._older, this._newest, this._skipped);

  /// Looks for the portlets of [app], and checks their signatures. None is started yet, see [startWithApp].
  ///
  /// On macOS the app must not run in Apple's sandbox, which keeps it from loading code from outside.
  ///
  /// [base] is the folder of `portal.json`, [data] the one where the portal and each portlet keep their data. [builtIn] are
  /// portlets that are part of the app; they need no signature, and no other one with the same `id` is used beside them.
  static Future<Portlets> open({
    required AppDefinition app,
    required Directory base,
    required Directory data,
    List<BuiltInPortlet> builtIn = const [],
    void Function(String)? log,
    @visibleForTesting NativePortlets? native,
    @visibleForTesting String? flutterVersion = FlutterVersion.version,
    @visibleForTesting bool release = kReleaseMode,
  }) async {
    final trust = Trust.of(app, base, log: log ?? debugPrint);
    final verdicts = await trust.judge(portletFolders(_folders(app, base)));
    return Portlets.find(
      app: app,
      base: base,
      data: data,
      builtIn: builtIn,
      log: log,
      native: native,
      flutterVersion: flutterVersion,
      release: release,
      judge: (folder) => verdicts[folder.path] ?? (maker: null, why: 'it was not there when the app looked'),
      judgeAgain: (folder) async => (await trust.judge([folder]))[folder.path]!.why,
    );
  }

  static List<Directory> _folders(AppDefinition app, Directory base) => [
    for (final each in app.folders) Directory.fromUri(base.absolute.uri.resolve('$each/')),
  ];

  /// For tests: with verdicts of their own about who made a portlet. An app uses [open].
  @visibleForTesting
  factory Portlets.find({
    required AppDefinition app,
    required Directory base,
    required Directory data,
    required Verdict Function(Directory folder) judge,
    Future<String?> Function(Directory folder)? judgeAgain,
    List<BuiltInPortlet> builtIn = const [],
    void Function(String)? log,
    NativePortlets? native,
    String? flutterVersion = FlutterVersion.version,
    bool release = kReleaseMode,
  }) {
    final side = native ?? LoadedPortlets();
    final tell = log ?? debugPrint;
    final skipped = SkippedVersions(File('${data.path}/portal/skipped_versions.json'), log: tell);
    final found = findPortlets(
      judge: judge,
      folders: _folders(app, base),
      isSkipped: (manifest) => skipped.isSkipped(manifest.id, '${manifest.version}'),
      whyUnfit: (manifest) {
        // A portlet is compiled code; the engine of a debug build cannot run it.
        if (!release) return 'portlets run only in a release build of the app';
        if (flutterVersion == null) return 'the app does not know its version of Flutter';
        return manifest.whyUnfit(flutterVersion: flutterVersion);
      },
    );
    final leftOut = [...found.leftOut];
    final byId = <String, InstalledPortlet>{};
    final starts = <String, PortletStart>{};
    for (final each in builtIn) {
      final checked = Manifest.check(each.description);
      final nowhere = Directory('built into the app');
      if (checked.value case final manifest? when !byId.containsKey(manifest.id)) {
        byId[manifest.id] = InstalledPortlet(manifest, nowhere, isBuiltIn: true);
        starts[manifest.id] = each.start;
      } else {
        final why = [for (final fault in checked.faults) '$fault'];
        leftOut.add(LeftOut(nowhere, why.isEmpty ? ['its id is used twice'] : why, checked.value));
      }
    }
    for (final each in found.used) {
      if (byId[each.manifest.id]?.isBuiltIn ?? false) {
        leftOut.add(LeftOut(each.folder, ['a portlet with this id is part of the app'], each.manifest));
      } else {
        byId[each.manifest.id] = each;
      }
    }
    final inside = BuiltInPortlets(starts, log: tell);
    final all = [
      for (final group in app.arrange(byId.keys))
        for (final id in group)
          Portlet(
            byId[id]!,
            byId[id]!.isBuiltIn ? inside : side,
            Directory('${data.path}/portlets'),
            tell,
            // Again, since it may be loaded long after it was found.
            whyUntrusted: judgeAgain == null || byId[id]!.isBuiltIn ? null : () => judgeAgain(byId[id]!.folder),
          ),
    ];
    final portlets = Portlets._(app, side, all, leftOut, inside, found.older, found.newest, skipped);
    side.heard = inside.heard = (id, json) => portlets[id]?.heard(json);
    side.keyboardMoved = (id) => portlets.keyboardMoved?.call(id);
    side.alertPressed = (name) => portlets.alertPressed?.call(name);
    for (final each in leftOut) {
      tell('left out $each');
    }
    for (final each in portlets.problems) {
      tell(each);
    }
    return portlets;
  }

  final AppDefinition _app;
  final NativePortlets _side;

  /// The portlets in use, in the order of the menu. Most are not started yet.
  final List<Portlet> all;

  /// Those among them that are part of the app.
  final BuiltInPortlets builtIn;

  /// What was found and is not used, with the reasons, for the person to see.
  final List<LeftOut> leftOut;
  final Map<String, List<InstalledPortlet>> _older;
  final Map<String, InstalledPortlet> _newest;
  final SkippedVersions _skipped;
  final _next = <String, String>{};

  /// Gets the `id` of the portlet that has the keyboard now, or null for the portal.
  void Function(String? id)? keyboardMoved;

  /// Gets the name of a notification of the operating system the person pressed.
  void Function(String name)? alertPressed;

  /// Starts those that want to run with the app. Whoever wants to hear what they say at once has to listen before.
  void startWithApp() {
    for (final each in all) {
      if (each.manifest.start == Start.withApp) each.start();
    }
  }

  /// Opens a page of the internet in the browser.
  Future<void> browse(Uri url) => _side.browse(url);

  /// Shows outside of the window who the app is: see [NativePortlets.showApp].
  Future<void> showApp({required String name, String? icon}) => _side.showApp(id: _app.id, name: name, icon: icon);

  /// Shows a notification of the operating system: see [NativePortlets.alert].
  Future<void> alert({required String name, required String title, required String text}) =>
      _side.alert(name: name, title: title, text: text);

  /// Takes it away.
  Future<void> endAlert(String name) => _side.endAlert(name);

  Portlet? operator [](String id) => all.where((each) => each.id == id).firstOrNull;

  /// The portlet that opens addresses of this kind; null if there is none.
  Portlet? openerOf(String kind) {
    final openers = all.where((each) => each.manifest.opens.any((opening) => opening.kind == kind)).toList();
    return openers.where((each) => each.id == _app.openWith[kind]).firstOrNull ?? openers.firstOrNull;
  }

  /// What does not fit together, in words: links that lead nowhere, and kinds of address nobody or more than one opens.
  List<String> get problems {
    final openers = <String, List<String>>{};
    for (final each in all) {
      for (final opening in each.manifest.opens) {
        (openers[opening.kind] ??= []).add(each.id);
      }
    }
    return [
      for (final each in deadLinks(all.map((each) => each.manifest))) '$each',
      for (final MapEntry(key: kind, value: id) in _app.openWith.entries)
        if (!(openers[kind]?.contains(id) ?? false))
          'openWith.$kind: the portlet "$id" is missing or does not open "$kind"',
      for (final MapEntry(key: kind, value: ids) in openers.entries)
        if (ids.length > 1 && !ids.contains(_app.openWith[kind]))
          '"$kind" is opened by ${ids.join(' and ')}; "openWith" does not say which one, so the first is used',
    ];
  }

  /// The version [goBack] leads to; null if there is no older one that fits.
  String? versionBefore(String id) =>
      (this[id]?.installed.isBuiltIn ?? false) ? null : _older[id]?.firstOrNull?.manifest.version.toString();

  /// From the next start on the portlet runs in the version before. False if there is none.
  bool goBack(String id) {
    final portlet = this[id];
    if (portlet == null || versionBefore(id) == null) return false;
    _skipped.skip(id, '${portlet.manifest.version}');
    _next[id] = versionBefore(id)!;
    return true;
  }

  /// The newest version that fits, if the person went back from it; null if the newest runs.
  String? newestVersion(String id) => _newest[id]?.manifest.version.toString();

  /// From the next start on the newest fitting version of the portlet runs again.
  void useNewest(String id) {
    _skipped.forget(id);
    if (newestVersion(id) case final newest?) {
      _next[id] = newest;
    } else {
      _next.remove(id);
    }
  }

  /// The version that runs from the next start on, if the person chose another one than runs now.
  String? nextVersion(String id) => _next[id];
}
