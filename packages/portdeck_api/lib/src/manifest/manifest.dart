/// The file `portlet.json`: its fields and what must be true of them.
library;

import 'package:pub_semver/pub_semver.dart';

import '../check/field_reader.dart';
import '../check/names.dart';
import '../check/problem.dart';
import '../message/message.dart' show apiVersion;
import 'address.dart';
import 'menu.dart';

/// When the portal loads a portlet.
enum Start {
  withApp('with-app'),
  onOpen('on-open');

  const Start(this.text);
  final String text;
}

/// A kind of address the portlet opens, and the view that shows it.
typedef Opening = ({String kind, String view});

/// A type of event the portlet wants. With [wakes] the portal loads the portlet for it.
typedef Listening = ({String type, bool wakes});

/// A service and the version offered.
typedef Offer = ({String service, Version version});

/// A service and the versions that fit.
typedef Need = ({String service, VersionConstraint version});

/// Something the portlet can do from the toolbar or the search. It has either [opens] or [does].
class PortletAction {
  const PortletAction({required this.id, required this.label, required this.place, this.icon, this.opens, this.does});
  final String id, label, place;
  final String? icon, opens, does;
}

/// What `portlet.json` says about a portlet.
class Manifest {
  const Manifest({
    required this.id,
    required this.name,
    required this.version,
    required this.api,
    this.flutter,
    this.library,
    this.maker,
    this.license,
    this.website,
    this.start = Start.onOpen,
    this.hasSettings = false,
    this.hasHelp = false,
    this.menu = const [],
    this.opens = const [],
    this.actions = const [],
    this.sends = const [],
    this.listens = const [],
    this.offers = const [],
    this.needs = const [],
  });

  final String id, name;
  final Version version;

  /// The [apiVersion] and the version of Flutter it was built with.
  final int api;
  final String? flutter;

  /// The file to load, in the folder of the portlet.
  final String? library;
  final String? maker, license, website;
  final Start start;

  /// Whether it can show a view of the kind `settings` or `help`, the fields `settings` and `help`.
  final bool hasSettings, hasHelp;

  /// The main item, if the portlet has one, and items for the menus of others, which have a `parent`.
  final List<MenuItem> menu;
  final List<Opening> opens;
  final List<PortletAction> actions;
  final List<String> sends;
  final List<Listening> listens;
  final List<Offer> offers;
  final List<Need> needs;

  static const _version = 'a version with three numbers, such as "1.2.0"';

  /// Reads the text of a `portlet.json`. [built] is for a finished portlet: it must also name its library and its Flutter,
  /// which the build adds.
  static Checked<Manifest> check(String text, {bool built = false}) {
    final problems = <Problem>[];
    final from = FieldReader.parse(text, problems);
    if (from == null) return Checked(null, problems);

    // First, and alone: what else a newer file holds cannot be judged here.
    final api = from.integer('api', needed: true);
    if (api != null && api > apiVersion) {
      from.fault(
        'api',
        'the portlet needs version $api of the portlet API, this portal knows versions up to $apiVersion',
      );
      return Checked(null, problems);
    }
    if (api != null && api < 1) from.fault('api', 'must be 1 or more');

    final id = from.text('id', needed: true, form: domainName, formInWords: domainNameInWords);
    final name = from.text('name', needed: true);
    final version = _parse(from, 'version', Version.parse, _version);
    final flutter = from.text('flutter', needed: built);
    final library = from.text('library', needed: built);
    if (library != null && (library.contains(RegExp(r'[/\\]')) || library.startsWith('.'))) {
      from.fault('library', '"$library" must be a file in the folder of the portlet, without a path');
    }
    final maker = from.text('maker'), license = from.text('license');
    final website = from.text(
      'website',
      form: RegExp(r'^https?://\S+$'),
      formInWords: 'an address that begins with https://',
    );
    final start = from.choice('start', Start.values.map((each) => each.text));
    final settings = from.flag('settings') ?? false, help = from.flag('help') ?? false;

    final menu = MenuItem.read(from);

    final opens = <Opening>[];
    for (final each in from.objects('opens')) {
      final kind = each.text('address', needed: true, form: kindName, formInWords: kindNameInWords);
      final view = each.text('view', needed: true);
      each.finish();
      if (kind == null || view == null) continue;
      if (opens.any((other) => other.kind == kind)) each.fault('address', '"$kind" is named twice');
      opens.add((kind: kind, view: view));
    }

    final actions = <PortletAction>[];
    for (final each in from.objects('actions')) {
      final action = _action(each);
      if (action == null) continue;
      if (actions.any((other) => other.id == action.id)) each.fault('id', '"${action.id}" is used by another action');
      actions.add(action);
    }

    final sends = from.texts('sends', form: domainName, formInWords: domainNameInWords);
    final listens = <Listening>[];
    for (final each in from.objects('listens')) {
      final type = each.text('type', needed: true, form: domainName, formInWords: domainNameInWords);
      final wakes = each.flag('wakes') ?? false;
      each.finish();
      if (type != null) listens.add((type: type, wakes: wakes));
    }

    final offers = <Offer>[], needs = <Need>[];
    for (final each in from.objects('offers')) {
      final service = each.text('service', needed: true, form: domainName, formInWords: domainNameInWords);
      final version = _parse(each, 'version', Version.parse, _version);
      each.finish();
      if (service != null && version != null) offers.add((service: service, version: version));
    }
    for (final each in from.objects('needs')) {
      final service = each.text('service', needed: true, form: domainName, formInWords: domainNameInWords);
      final version = _parse(each, 'version', VersionConstraint.parse, 'a range of versions, such as "^1.2.0"');
      each.finish();
      if (service != null && version != null) needs.add((service: service, version: version));
    }
    from.finish();

    if (id == null || name == null || version == null || api == null) return Checked(null, problems);
    final manifest = Manifest(
      id: id,
      name: name,
      version: version,
      api: api,
      flutter: flutter,
      library: library,
      maker: maker,
      license: license,
      website: website,
      start: start == Start.withApp.text ? Start.withApp : Start.onOpen,
      hasSettings: settings,
      hasHelp: help,
      menu: menu,
      opens: opens,
      actions: actions,
      sends: sends,
      listens: listens,
      offers: offers,
      needs: needs,
    );
    for (final link in manifest.linksToOthers) {
      problems.add(
        Problem(
          link.from,
          'opens "${link.address}", but "opens" does not name "${link.address.kind}"; '
          'without another portlet that opens it, it leads nowhere',
          isHint: true,
        ),
      );
    }
    return Checked(manifest, problems);
  }

  static T? _parse<T>(FieldReader from, String name, T Function(String) parse, String inWords) {
    final text = from.text(name, needed: true);
    if (text == null) return null;
    try {
      return parse(text);
    } on FormatException {
      from.fault(name, '"$text" must be $inWords');
      return null;
    }
  }

  static PortletAction? _action(FieldReader from) {
    final id = from.text('id', needed: true), label = from.text('label', needed: true), icon = from.icon('icon');
    final place = from.choice('place', ['toolbar', 'search'], needed: true);
    final opens = from.text('opens'), does = from.text('does');
    if (opens != null && Address.tryParse(opens) == null) from.fault('opens', '"$opens" must be ${Address.inWords}');
    if (from.has('opens') == from.has('does')) from.fault('opens', 'an action has either "opens" or "does"');
    from.finish();
    if (id == null || label == null || place == null) return null;
    return PortletAction(id: id, label: label, place: place, icon: icon, opens: opens, does: does);
  }

  /// Links in the menu and the actions to kinds of address this portlet does not open itself.
  Iterable<({String from, Address address})> get linksToOthers sync* {
    final own = {for (final each in opens) each.kind};
    final links = [
      for (final item in menu.expand((each) => each.all)) ('menu item "${item.id}"', item.opens),
      for (final action in actions) ('action "${action.id}"', action.opens),
    ];
    for (final (from, text) in links) {
      final address = text == null ? null : Address.tryParse(text);
      if (address != null && !own.contains(address.kind)) yield (from: from, address: address);
    }
  }

  /// Why this portlet cannot run in an app built with the Flutter version [flutterVersion]; null if it can.
  ///
  /// Portlet and app share one Flutter engine library, so the versions must be the same.
  String? whyUnfit({required String flutterVersion}) {
    if (flutter == flutterVersion) return null;
    if (flutter == null) return 'the portlet does not say which version of Flutter it was built with';
    return 'the portlet was built with Flutter $flutter, the app with Flutter $flutterVersion';
  }
}

/// Links that lead nowhere even with all of [portlets] together. The portal asks this when it knows which ones it has.
List<Problem> deadLinks(Iterable<Manifest> portlets) {
  final kinds = {for (final each in portlets) ...each.opens.map((opening) => opening.kind)};
  return [
    for (final portlet in portlets)
      for (final link in portlet.linksToOthers)
        if (!kinds.contains(link.address.kind))
          Problem(
            '${portlet.id}, ${link.from}',
            'opens "${link.address}", but no portlet opens "${link.address.kind}"',
          ),
  ];
}
