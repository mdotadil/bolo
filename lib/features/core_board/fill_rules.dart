import '../../models/core_vocab.dart';

class FillToken {
  const FillToken({required this.id, required this.label, this.type});

  final String id;

  /// Already in the active language and gender.
  final String label;

  /// Null matches no `@type`.
  final WordType? type;
}

typedef _Matcher = bool Function(FillToken);
typedef _Rule = ({List<_Matcher> match, String m, String f});

final _ref = RegExp(r'\$(\d+)');

class FillRuleSet {
  const FillRuleSet._(this._rules);

  /// No rules: every sentence passes through.
  static const empty = FillRuleSet._([]);

  final List<_Rule> _rules;

  /// Throws [FormatException] on a malformed file, a bad rule or an old `take` key.
  factory FillRuleSet.fromJson(Map<String, dynamic> json) {
    final sets = <String, Set<String>>{};
    final rawSets = json['sets'] ?? const <String, dynamic>{};
    if (rawSets is! Map) throw const FormatException('sets is not a map');
    for (final e in rawSets.entries) {
      final ids = e.value;
      if (ids is! List || ids.any((id) => id is! String)) {
        throw FormatException('bad set ${e.key}');
      }
      sets[e.key as String] = {...ids.cast<String>()};
    }
    final rules = json['rules'];
    if (rules is! List) throw const FormatException('rules is not a list');
    return FillRuleSet._([for (final r in rules) _rule(r, sets)]);
  }

  static _Rule _rule(Object? raw, Map<String, Set<String>> sets) {
    final bad = FormatException('bad rule: $raw');
    // `take` is the old chained format.
    if (raw is! Map || raw.containsKey('take')) throw bad;
    final match = raw['match'];
    if (match is! List || match.isEmpty) throw bad;
    final say = raw['say'];
    final m = say is Map ? say['m'] : say;
    final f = say is Map ? say['f'] : say;
    if (m is! String || f is! String) throw bad;
    if (m.trim().isEmpty || f.trim().isEmpty) throw bad;
    for (final ref in _ref.allMatches('$m $f')) {
      final k = int.parse(ref[1]!);
      if (k < 1 || k > match.length) throw bad;
    }
    return (match: [for (final x in match) _matcher(x, sets)], m: m, f: f);
  }

  static _Matcher _matcher(Object? raw, Map<String, Set<String>> sets) {
    final bad = FormatException('bad matcher: $raw');
    if (raw is! String) throw bad;
    if (raw.startsWith('@')) {
      final type = WordType.values.asNameMap()[raw.substring(1)];
      if (type == null) throw bad;
      return (t) => t.type == type;
    }
    if (raw.startsWith('#')) {
      final ids = sets[raw.substring(1)];
      if (ids == null) throw bad;
      return (t) => ids.contains(t.id);
    }
    return (t) => t.id == raw;
  }
}

/// Says [tokens] with the first rule that covers the whole sentence, or as
/// tapped when there is none.
String fillWithRules(
  List<FillToken> tokens,
  FillRuleSet rules, {
  required bool female,
}) {
  bool matches(_Rule r) {
    if (r.match.length != tokens.length) return false;
    for (var i = 0; i < tokens.length; i++) {
      if (!r.match[i](tokens[i])) return false;
    }
    return true;
  }

  final rule = rules._rules.where(matches).firstOrNull;
  if (rule == null) return tokens.map((t) => t.label).join(' ');
  return (female ? rule.f : rule.m).replaceAllMapped(
    _ref,
    (ref) => tokens[int.parse(ref[1]!) - 1].label,
  );
}
