import 'dart:convert';

import 'package:bolo/features/core_board/fill_rules.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:flutter_test/flutter_test.dart';

const _json = r'''
{"version": 1,
 "sets": {"places": ["park", "zoo"]},
 "rules": [
  {"match": ["i", "not", "@describe"], "take": 1, "say": "I am"},
  {"match": ["want", "@action"], "take": 1, "say": "$1 to"},
  {"match": ["go", "#places"], "take": 1, "say": "$1 to the"},
  {"match": ["you", "@describe"], "say": {"m": "you are a $2 boy", "f": "you are a $2 girl"}},
  {"match": ["where", "@people"], "say": "$2 where is"},
  {"match": ["more"], "say": "first"},
  {"match": ["more"], "say": "second"}
 ]}''';

FillToken t(String id, [WordType? type]) =>
    FillToken(id: id, label: id == 'i' ? 'I' : id, type: type);

void main() {
  final rules = FillRuleSet.fromJson(jsonDecode(_json) as Map<String, dynamic>);

  void check(
    String name,
    List<FillToken> tokens,
    String expected, {
    bool female = false,
  }) => test(name, () {
    expect(fillWithRules(tokens, rules, female: female), expected);
  });

  check('take 1 rules chain', [
    t('i'),
    t('want', WordType.action),
    t('go', WordType.action),
    t('park', WordType.thing),
  ], 'I want to go to the park');
  check(r'$n reorders', [
    t('where', WordType.question),
    t('mom', WordType.people),
  ], 'mom where is');
  check(
    'gender picks the f form',
    [t('you', WordType.people), t('happy', WordType.describe)],
    'you are a happy girl',
    female: true,
  );
  check('first rule in file order wins', [
    t('more', WordType.describe),
  ], 'first');
  check('no rule: labels joined', [
    t('water', WordType.thing),
    t('ball', WordType.thing),
  ], 'water ball');
  check('empty sentence', [], '');
  check('rule longer than what is left does not match', [
    t('want', WordType.action),
  ], 'want');
  check('set miss does not match', [
    t('go', WordType.action),
    t('ball', WordType.thing),
  ], 'go ball');
  check('null type matches no @type', [
    t('want', WordType.action),
    t('photo'),
  ], 'want photo');
  check('take 1 leaves the looked-ahead words in place', [
    t('i'),
    t('not', WordType.little),
    t('happy', WordType.describe),
  ], 'I am not happy');

  test('malformed file throws FormatException', () {
    for (final bad in [
      '{"rules":[{"match":"oops","say":"x"}]}',
      '{"rules":[{"match":["@nonsense"],"say":"x"}]}',
      '{"rules":[{"match":["#nowhere"],"say":"x"}]}',
      '{"rules":[{"match":["a"],"take":0,"say":"x"}]}',
      r'{"rules":[{"match":["a"],"say":"$2"}]}',
    ]) {
      expect(
        () => FillRuleSet.fromJson(jsonDecode(bad) as Map<String, dynamic>),
        throwsFormatException,
        reason: bad,
      );
    }
  });

  test('empty rule set passes words through', () {
    expect(
      fillWithRules([t('i'), t('want')], FillRuleSet.empty, female: false),
      'I want',
    );
  });
}
