import 'dart:convert';

import 'package:bolo/features/core_board/fill_rules.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:flutter_test/flutter_test.dart';

const _json = r'''
{"version": 1,
 "sets": {"places": ["park", "zoo"]},
 "rules": [
  {"match": ["i", "want", "go", "#places"], "say": "I want to go to the $4"},
  {"match": ["i", "want", "@action"], "say": "I want to $3"},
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

  final want = t('want', WordType.action);
  final go = t('go', WordType.action);

  check('a pattern covers the whole sentence', [
    t('i'),
    want,
    go,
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
  check('gender picks the m form', [
    t('you', WordType.people),
    t('happy', WordType.describe),
  ], 'you are a happy boy');
  check('first rule in file order wins', [
    t('more', WordType.describe),
  ], 'first');
  check('no rule: labels joined', [
    t('water', WordType.thing),
    t('ball', WordType.thing),
  ], 'water ball');
  check('empty sentence', [], '');
  check('a pattern shorter than the sentence does not match', [
    t('i'),
    want,
    go,
    t('ball', WordType.thing),
  ], 'I want go ball');
  check('a pattern longer than the sentence does not match', [
    t('i'),
    want,
  ], 'I want');
  check('a word before the pattern stops the match', [
    t('mom', WordType.people),
    t('i'),
    want,
    go,
  ], 'mom I want go');
  check('set miss does not match', [
    t('i'),
    want,
    go,
    t('shop', WordType.thing),
  ], 'I want go shop');
  check('null type matches no @type', [
    t('i'),
    want,
    t('photo'),
  ], 'I want photo');

  for (final (name, rule) in [
    ('match is not a list', '{"match":"oops","say":"x"}'),
    ('unknown @type', '{"match":["@nonsense"],"say":"x"}'),
    ('unknown #set', '{"match":["#nowhere"],"say":"x"}'),
    ('empty match', '{"match":[],"say":"x"}'),
    (r'$k beyond the match', r'{"match":["a"],"say":"$2"}'),
    ('blank say', '{"match":["a"],"say":" "}'),
    ('blank m', '{"match":["a"],"say":{"m":"","f":"x"}}'),
    ('blank f', '{"match":["a"],"say":{"m":"x","f":""}}'),
    ('old take key', '{"match":["a"],"take":1,"say":"x"}'),
  ]) {
    test('FormatException: $name', () {
      expect(
        () => FillRuleSet.fromJson(
          jsonDecode('{"rules":[$rule]}') as Map<String, dynamic>,
        ),
        throwsFormatException,
      );
    });
  }

  test('empty rule set passes words through', () {
    expect(
      fillWithRules([t('i'), t('want')], FillRuleSet.empty, female: false),
      'I want',
    );
  });
}
