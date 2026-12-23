/// What is wrong with a description file, told in words.
library;

/// One thing found in a file.
class Problem {
  const Problem(this.at, this.text, {this.isHint = false});

  /// The field, such as `menu.items[0].opens`; empty for the file as a whole.
  final String at;

  /// What is wrong, as the end of a sentence that begins with the field.
  final String text;

  /// A hint does not keep the file from being used. A newer version may know what this one does not.
  final bool isHint;

  @override
  String toString() => at.isEmpty ? text : '$at: $text';
}

/// What reading a file led to: a [value], unless there is a fault.
class Checked<T> {
  Checked(T? value, List<Problem> problems)
    : problems = List.unmodifiable(problems),
      value = problems.every((each) => each.isHint) ? value : null;

  final T? value;
  final List<Problem> problems;

  Iterable<Problem> get faults => problems.where((each) => !each.isHint);
  Iterable<Problem> get hints => problems.where((each) => each.isHint);
}
