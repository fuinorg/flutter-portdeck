/// The app definition `portal.json`: name, start page, order of the menu, sources of portlets.
library;

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/portdeck_api.dart';
import 'package:pub_semver/pub_semver.dart';

/// A button of the app: an icon, a text and the event a press sends. It belongs to no portlet.
class Control implements ToolbarEntry {
  const Control({required this.id, required this.label, required this.icon, required this.sends, this.urgent = false});
  final String id, label, icon;

  /// The type of the event.
  final String sends;

  /// Whether it stays visible in a narrow window.
  final bool urgent;
}

/// What can stand in the toolbar: a [Control], a [BuiltIn] or the [PortletActions].
sealed class ToolbarEntry {}

/// A button of the portal itself.
enum BuiltIn implements ToolbarEntry { search, options, about }

/// The place for the actions of all portlets, in the order of the menu.
class PortletActions implements ToolbarEntry {
  const PortletActions();
}

/// Whether the app is light or dark at first; [system] goes with the computer.
enum AppBrightness { system, light, dark }

/// What `portal.json` says about the app.
class AppDefinition {
  const AppDefinition({
    required this.id,
    required this.name,
    required this.version,
    this.icon,
    this.start,
    this.folders = const [],
    this.trustedKeys = const [],
    this.color,
    this.font,
    this.textSize = 1,
    this.brightness = AppBrightness.system,
    this.menu = const [],
    this.belowMenu = const [],
    this.toolbar = const [],
    this.context = const [],
    this.openWith = const {},
  });

  final String id, name;
  final Version version;

  /// A file, seen from the folder of `portal.json`, as are [folders] and [trustedKeys].
  final String? icon;

  /// What the person sees first; null for the first page of the menu.
  final Address? start;

  /// Where portlets are looked for, and the keys whose portlets may start.
  final List<String> folders, trustedKeys;

  /// The color of the look, as 0xAARRGGBB.
  final int? color;

  /// The name of a font; null for the usual one.
  final String? font;

  /// How large text is at first, see [Look.textSize].
  final double textSize;
  final AppBrightness brightness;

  /// The `id`s of portlets in the order of the menu, and [line]s.
  final List<String> menu;
  final List<Control> belowMenu;
  final List<ToolbarEntry> toolbar;

  /// The names of the shared selection.
  final List<String> context;

  /// Which portlet opens a kind of address that several open: from the kind to the `id`.
  final Map<String, String> openWith;

  /// What stands in [menu] for a line.
  static const line = '---';

  /// Reads the text of a `portal.json`.
  static Checked<AppDefinition> check(String text) {
    final problems = <Problem>[];
    final from = FieldReader.parse(text, problems);
    if (from == null) return Checked(null, problems);

    final id = from.text('id', needed: true, form: domainName, formInWords: domainNameInWords);
    final name = from.text('name', needed: true);
    final version = _version(from);
    final icon = from.text('icon');
    final start = _start(from);

    final portlets = from.object('portlets');
    final folders = portlets?.texts('folders'), trustedKeys = portlets?.texts('trustedKeys');
    portlets?.finish();

    final theme = from.object('theme');
    final color = theme?.text('color', form: RegExp(r'^#[0-9a-fA-F]{6}$'), formInWords: 'a color such as "#006a6a"');
    final font = theme?.text('font');
    final textSize = theme?.number('textSize', min: Look.minTextSize, max: Look.maxTextSize);
    final brightness = theme?.choice('brightness', AppBrightness.values.map((each) => each.name));
    theme?.finish();

    final menu = _menu(from);
    final controls = <String>{};
    final belowMenu = [for (final each in from.objects('belowMenu')) ?_control(each, controls)];
    final toolbar = _toolbar(from, controls);
    final context = from.texts('context');
    final openWith = _openWith(from);
    from.finish();

    if (id == null || name == null || version == null) return Checked(null, problems);
    final app = AppDefinition(
      id: id,
      name: name,
      version: version,
      icon: icon,
      start: start,
      folders: folders ?? const [],
      trustedKeys: trustedKeys ?? const [],
      color: color == null ? null : 0xff000000 | int.parse(color.substring(1), radix: 16),
      font: font,
      textSize: textSize ?? 1,
      brightness: AppBrightness.values.asNameMap()[brightness] ?? AppBrightness.system,
      menu: menu,
      belowMenu: belowMenu,
      toolbar: toolbar,
      context: context,
      openWith: openWith,
    );
    return Checked(app, problems);
  }

  static Version? _version(FieldReader from) {
    final text = from.text('version', needed: true);
    if (text == null) return null;
    try {
      return Version.parse(text);
    } on FormatException {
      from.fault('version', '"$text" must be a version with three numbers, such as "1.2.0"');
      return null;
    }
  }

  static Address? _start(FieldReader from) {
    final text = from.text('start');
    final start = text == null ? null : Address.tryParse(text);
    if (text != null && start == null) from.fault('start', '"$text" must be ${Address.inWords}');
    return start;
  }

  static List<String> _menu(FieldReader from) {
    final menu = from.texts('menu');
    final seen = <String>{};
    for (final (at, each) in menu.indexed) {
      if (each == line) continue;
      if (!domainName.hasMatch(each)) {
        from.fault(
          'menu[$at]',
          '"$each" must be the id of a portlet, such as "org.example.machines", or "$line" for a line',
        );
      } else if (!seen.add(each)) {
        from.fault('menu[$at]', '"$each" stands in the menu twice');
      }
    }
    return menu;
  }

  static Control? _control(FieldReader from, Set<String> ids) {
    final id = from.text('id', needed: true), label = from.text('label', needed: true);
    final icon = from.icon('icon', needed: true);
    final sends = from.text('sends', needed: true, form: domainName, formInWords: domainNameInWords);
    final urgent = from.flag('urgent') ?? false;
    from.finish();
    if (id != null && !ids.add(id)) from.fault('id', '"$id" is used by another control');
    if (id == null || label == null || icon == null || sends == null) return null;
    return Control(id: id, label: label, icon: icon, sends: sends, urgent: urgent);
  }

  static List<ToolbarEntry> _toolbar(FieldReader from, Set<String> controls) {
    final toolbar = <ToolbarEntry>[];
    for (final each in from.objects('toolbar')) {
      final kinds = [
        for (final kind in const ['builtIn', 'sends', 'portlets'])
          if (each.has(kind)) kind,
      ];
      if (kinds.length != 1) {
        each.fault('', 'must have exactly one of builtIn, sends or portlets');
        continue;
      }
      if (kinds.single == 'sends') {
        if (_control(each, controls) case final control?) toolbar.add(control);
        continue;
      }
      final ToolbarEntry entry;
      if (kinds.single == 'builtIn') {
        final name = each.choice('builtIn', BuiltIn.values.map((each) => each.name));
        if (name == null) continue;
        entry = BuiltIn.values.byName(name);
      } else {
        if (each.flag('portlets') != true) {
          each.fault('portlets', 'must be true');
          continue;
        }
        entry = const PortletActions();
      }
      each.finish();
      if (toolbar.contains(entry)) each.fault(kinds.single, 'stands in the toolbar twice');
      toolbar.add(entry);
    }
    return toolbar;
  }

  static Map<String, String> _openWith(FieldReader from) {
    final reader = from.object('openWith');
    if (reader == null) return const {};
    return {
      for (final kind in reader.names)
        if (!kindName.hasMatch(kind))
          ..._noKind(reader, kind)
        else
          kind: ?reader.text(kind, needed: true, form: domainName, formInWords: domainNameInWords),
    };
  }

  static Map<String, String> _noKind(FieldReader from, String kind) {
    from.fault(kind, 'the name before the colon must be $kindNameInWords');
    return const {};
  }

  /// The order of the main items: groups with a line between them.
  ///
  /// [installed] are the `id`s of the portlets there are. One that the menu does not name stands at the end; a name without
  /// a portlet is skipped, and so is a line that would separate nothing.
  List<List<String>> arrange(Iterable<String> installed) {
    final rest = {...installed};
    final groups = <List<String>>[[]];
    for (final each in menu) {
      if (each == line) {
        if (groups.last.isNotEmpty) groups.add([]);
      } else if (rest.remove(each)) {
        groups.last.add(each);
      }
    }
    groups.last.addAll(rest);
    if (groups.last.isEmpty) groups.removeLast();
    return groups;
  }
}
