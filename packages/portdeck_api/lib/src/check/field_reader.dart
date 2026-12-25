/// Reads the fields of a JSON object and notes what does not fit.
library;

import 'dart:convert';

import 'icon_names.g.dart';
import 'problem.dart';

/// Takes the fields of one JSON object. A field that is missing or of the wrong kind becomes a [Problem], and the reading
/// goes on, so that a team sees everything at once.
class FieldReader {
  FieldReader._(this._json, this.at, this._problems);

  /// Reads [text] as a JSON object; null and a problem if it is none.
  static FieldReader? parse(String text, List<Problem> problems) {
    try {
      return of(jsonDecode(text), '', problems);
    } on FormatException catch (error) {
      final offset = error.offset;
      final line = offset == null ? '' : ' in line ${'\n'.allMatches(text.substring(0, offset)).length + 1}';
      problems.add(Problem('', 'the file is not valid JSON$line: ${error.message}'));
      return null;
    }
  }

  static FieldReader? of(Object? json, String at, List<Problem> problems) {
    if (json is Map<String, Object?>) return FieldReader._(json, at, problems);
    problems.add(Problem(at, 'must be an object in braces'));
    return null;
  }

  final Map<String, Object?> _json;

  /// Where this object stands in the file.
  final String at;
  final List<Problem> _problems;
  final _known = <String>{};

  /// The names of all fields there are.
  Iterable<String> get names => _json.keys;

  // An empty name stands for the object itself.
  String _path(String name) => name.isEmpty ? at : (at.isEmpty ? name : '$at.$name');

  void fault(String name, String text) => _problems.add(Problem(_path(name), text));
  void hint(String name, String text) => _problems.add(Problem(_path(name), text, isHint: true));

  bool has(String name) => _json[name] != null;

  /// The field as it stands there. It counts as known.
  Object? raw(String name) {
    _known.add(name);
    return _json[name];
  }

  T? _take<T>(String name, String kind, bool needed) {
    final value = raw(name);
    if (value is T && value != null) return value;
    if (value != null) {
      fault(name, 'must be $kind');
    } else if (needed) {
      fault(name, 'is missing');
    }
    return null;
  }

  /// A text that is not empty. With [form] it must match; [formInWords] says how it should look.
  String? text(String name, {bool needed = false, RegExp? form, String formInWords = ''}) {
    final value = _take<String>(name, 'a text', needed);
    if (value == null) return null;
    if (value.trim().isEmpty) {
      fault(name, 'must not be empty');
      return null;
    }
    if (form != null && !form.hasMatch(value)) {
      fault(name, '"$value" must be $formInWords');
      return null;
    }
    return value;
  }

  /// The name of an icon. An unknown one is a hint, since a newer version may have more.
  String? icon(String name, {bool needed = false}) {
    final value = text(name, needed: needed);
    if (value != null && !iconNames.contains(value)) {
      hint(
        name,
        '"$value" is not a name of a Material icon, so a neutral one is shown; see https://fonts.google.com/icons',
      );
    }
    return value;
  }

  /// One of [values].
  String? choice(String name, Iterable<String> values, {bool needed = false}) {
    final value = text(name, needed: needed);
    if (value == null || values.contains(value)) return value;
    fault(name, '"$value" must be one of ${values.join(', ')}');
    return null;
  }

  int? integer(String name, {bool needed = false}) => _take<int>(name, 'a whole number', needed);

  /// A number from [min] to [max].
  double? number(String name, {required double min, required double max}) {
    final value = _take<num>(name, 'a number', false)?.toDouble();
    if (value == null || (value >= min && value <= max)) return value;
    fault(name, 'must be from $min to $max');
    return null;
  }

  bool? flag(String name) => _take<bool>(name, 'true or false', false);
  List<Object?> list(String name) => _take<List<Object?>>(name, 'a list in brackets', false) ?? const [];
  Map<String, Object?>? map(String name) => _take<Map<String, Object?>>(name, 'an object in braces', false);

  FieldReader? object(String name, {bool needed = false}) {
    final value = _take<Map<String, Object?>>(name, 'an object in braces', needed);
    return value == null ? null : FieldReader._(value, _path(name), _problems);
  }

  /// The objects of a list; anything else in it is a problem.
  Iterable<FieldReader> objects(String name) => [
    for (final (at, each) in list(name).indexed) ?of(each, '${_path(name)}[$at]', _problems),
  ];

  /// The texts of a list; anything else in it is a problem.
  List<String> texts(String name, {RegExp? form, String formInWords = 'a text'}) => [
    for (final (at, each) in list(name).indexed)
      if (each is String && each.isNotEmpty && (form?.hasMatch(each) ?? true))
        each
      else
        ..._notText('$name[$at]', each, formInWords),
  ];

  List<String> _notText(String name, Object? value, String formInWords) {
    fault(name, '${jsonEncode(value)} must be $formInWords');
    return const [];
  }

  /// To be called last: names the fields nobody asked for. They are hints, since a newer version may know them.
  void finish() {
    for (final name in _json.keys) {
      if (!_known.contains(name)) hint(name, 'is not a known field and is ignored');
    }
  }
}
