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
typedef _Rule = ({List<_Matcher> match, int take, String m, String f});

final _ref = RegExp(r'\$(\d+)');

class FillRuleSet {
  const FillRuleSet._(this._rules);

  /// No rules: every sentence passes through.
  static const empty = FillRuleSet._([]);

  final List<_Rule> _rules;

  /// Throws [FormatException] on a malformed file or an unknown `@type`.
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
    if (raw is! Map) throw bad;
    final match = raw['match'];
    if (match is! List || match.isEmpty) throw bad;
    // take below 1 would never advance.
    final take = raw['take'] ?? match.length;
    if (take is! int || take < 1 || take > match.length) throw bad;
    final say = raw['say'];
    final m = say is Map ? say['m'] : say;
    final f = say is Map ? say['f'] : say;
    if (m is! String || f is! String) throw bad;
    for (final ref in _ref.allMatches('$m $f')) {
      final k = int.parse(ref[1]!);
      if (k < 1 || k > match.length) throw bad;
    }
    return (
      match: [for (final x in match) _matcher(x, sets)],
      take: take,
      m: m,
      f: f,
    );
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

/// Rewrites [tokens] left to right, the first matching rule winning.
String fillWithRules(
  List<FillToken> tokens,
  FillRuleSet rules, {
  required bool female,
}) {
  bool matches(_Rule r, int p) {
    if (p + r.match.length > tokens.length) return false;
    for (var i = 0; i < r.match.length; i++) {
      if (!r.match[i](tokens[p + i])) return false;
    }
    return true;
  }

  final parts = <String>[];
  var p = 0;
  while (p < tokens.length) {
    final rule = rules._rules.where((r) => matches(r, p)).firstOrNull;
    if (rule == null) {
      parts.add(tokens[p].label);
      p++;
    } else {
      parts.add(
        (female ? rule.f : rule.m).replaceAllMapped(
          _ref,
          (ref) => tokens[p + int.parse(ref[1]!) - 1].label,
        ),
      );
      p += rule.take;
    }
  }
  return parts.join(' ');
}
