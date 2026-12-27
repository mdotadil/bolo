import 'dart:convert';
import 'dart:io';

import 'package:bolo/features/core_board/fill_rules.dart';
import 'package:bolo/models/board.dart';
import 'package:bolo/models/core_vocab.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

const _en = <(List<String>, String)>[
  (['i', 'want', 'go', 'park'], 'I want to go to the park'),
  (['i', 'hungry'], 'I am hungry'),
  (['where', 'mom'], 'where is mom'),
  (['i', 'not', 'want', 'milk'], 'I do not want milk'),
  (['open', 'bottle'], 'open the bottle'),
  (['i', 'want', 'eat', 'apple'], 'I want to eat an apple'),
  (['i', 'like', 'play', 'ball'], 'I like to play ball'),
  (['more', 'water'], 'more water'),
  (['he', 'tired'], 'he is tired'),
  (['i', 'want', 'go', 'toilet'], 'I want to go to the toilet'),
  (['i', 'not', 'hungry'], 'I am not hungry'),
  (['i', 'not', 'want', 'eat'], 'I do not want to eat'),
  (['i', 'not', 'can', 'swim'], 'I cannot swim'),
  (['i', 'can', 'go', 'park'], 'I can go to the park'),
  (['can', 'i', 'go', 'park'], 'can I go to the park'),
  (['can', 'i', 'more', 'water'], 'can I have more water'),
  (['can', 'you', 'help'], 'can you help me'),
  (['he', 'want', 'water'], 'he wants water'),
  (['he', 'want', 'go', 'house'], 'he wants to go home'),
  (['he', 'not', 'like', 'milk'], 'he does not like milk'),
  (['he', 'eat', 'apple'], 'he eats an apple'),
  (['mom', 'happy'], 'mom is happy'),
  (['friend', 'sad'], 'my friend is sad'),
  (['they', 'hungry'], 'they are hungry'),
  (['mom', 'not', 'hungry'], 'mom is not hungry'),
  (['you', 'good', 'boy'], 'you are a good boy'),
  (['where', 'you', 'go'], 'where are you going'),
  (['where', 'doctor'], 'where is the doctor'),
  (['where', 'toys'], 'where are the toys'),
  (['where', 'mine', 'bag'], 'where is my bag'),
  (['who', 'that'], 'who is that'),
  (['who', 'hungry'], 'who is hungry'),
  (['what', 'you', 'want', 'eat'], 'what do you want to eat'),
  (['what', 'you', 'do'], 'what are you doing'),
  (['why', 'he', 'sad'], 'why is he sad'),
  (['when', 'we', 'go', 'park'], 'when do we go to the park'),
  (['when', 'eid'], 'when is Eid'),
  (['i', 'want', 'go', 'house'], 'I want to go home'),
  (['i', 'want', 'go', 'school'], 'I want to go to school'),
  (['i', 'want', 'outside'], 'I want outside'),
  (['i', 'want', 'park'], 'I want park'),
  (['can', 'i', 'toilet'], 'can I toilet'),
  (['i', 'want', 'apple'], 'I want an apple'),
  (['i', 'want', 'banana'], 'I want a banana'),
  (['i', 'want', 'mom', 'read', 'book'], 'I want mom to read a book'),
  (['i', 'want', 'play', 'friend'], 'I want to play with my friend'),
  (['i', 'want', 'he', 'stop'], 'I want him to stop'),
  (['i', 'want', 'help'], 'I want help'),
  (['i', 'want', 'more', 'biscuit'], 'I want more biscuits'),
  (['i', 'want', 'water', 'cold'], 'I want water cold'),
  (['i', 'like', 'apple'], 'I like apples'),
  (['he', 'like', 'play', 'ball'], 'he likes to play ball'),
  (['head', 'hurts'], 'my head hurts'),
  (['he', 'head', 'hurts'], 'his head hurts'),
  (['i', 'sick'], 'I feel sick'),
  (['water', 'cold'], 'the water is cold'),
  (['toys', 'mine'], 'the toys are mine'),
  (['mine', 'ball'], 'my ball'),
  (['put', 'toys', 'in', 'bag'], 'put the toys in the bag'),
  (['play', 'with', 'he'], 'play with him'),
  (['look', 'ball'], 'look at the ball'),
  (['stop', 'music'], 'stop the music'),
  (['not', 'go'], 'do not go'),
  (['i', 'love', 'you'], 'I love you'),
  (['i', 'cold', 'water'], 'I cold water'),
  (['yes', 'please'], 'yes please'),
];

const _ur = <(List<String>, String)>[
  (['i', 'want', 'go', 'park'], 'مجھے پارک جانا ہے'),
  (['i', 'hungry'], 'مجھے بھوک لگی ہے'),
  (['where', 'mom'], 'امی کہاں ہیں'),
  (['i', 'not', 'want', 'milk'], 'مجھے دودھ نہیں چاہیے'),
  (['open', 'bottle'], 'بوتل کھولو'),
  (['i', 'want', 'eat', 'apple'], 'مجھے سیب کھانا ہے'),
  (['i', 'like', 'play', 'ball'], 'مجھے گیند کھیلنا پسند ہے'),
  (['more', 'water'], 'اور پانی'),
  (['he', 'tired'], 'اسے تھکن ہو رہی ہے'),
  (['i', 'want', 'go', 'toilet'], 'مجھے ٹوائلٹ جانا ہے'),
  (['i', 'want', 'water'], 'مجھے پانی چاہیے'),
  (['i', 'want', 'eat', 'bread'], 'مجھے روٹی کھانی ہے'),
  (['i', 'want', 'eat', 'rice'], 'مجھے چاول کھانے ہیں'),
  (['i', 'want', 'drink', 'tea'], 'مجھے چائے پینی ہے'),
  (['i', 'want', 'eat', 'breakfast'], 'مجھے ناشتہ کرنا ہے'),
  (['i', 'want', 'sleep'], 'مجھے سونا ہے'),
  (['i', 'want', 'draw'], 'مجھے ڈرائنگ کرنی ہے'),
  (['i', 'want', 'wash-hands'], 'مجھے ہاتھ دھونے ہیں'),
  (['i', 'want', 'play', 'ball'], 'مجھے گیند سے کھیلنا ہے'),
  (['i', 'want', 'play', 'toys'], 'مجھے کھلونوں سے کھیلنا ہے'),
  (['i', 'want', 'play', 'cricket'], 'مجھے کرکٹ کھیلنی ہے'),
  (['i', 'want', 'play', 'friend'], 'مجھے دوست کے ساتھ کھیلنا ہے'),
  (['i', 'want', 'go', 'shop'], 'مجھے دکان پر جانا ہے'),
  (['i', 'want', 'go', 'beach'], 'مجھے سمندر پر جانا ہے'),
  (['i', 'want', 'go', 'bedroom'], 'مجھے کمرے میں جانا ہے'),
  (['i', 'want', 'go', 'doctor'], 'مجھے ڈاکٹر کے پاس جانا ہے'),
  (['i', 'want', 'go', 'play'], 'مجھے کھیلنے جانا ہے'),
  (['i', 'want', 'outside'], 'مجھے چاہیے باہر'),
  (['i', 'want', 'toilet'], 'مجھے ٹوائلٹ چاہیے'),
  (['can', 'i', 'toilet'], 'سکتا ہوں میں ٹوائلٹ'),
  (['i', 'want', 'read', 'book'], 'مجھے کتاب پڑھنی ہے'),
  (['i', 'want', 'look', 'tv'], 'مجھے ٹی وی دیکھنا ہے'),
  (['i', 'want', 'open', 'bottle'], 'مجھے بوتل کھولنی ہے'),
  (['i', 'want', 'help'], 'مجھے مدد چاہیے'),
  (['i', 'want', 'mom'], 'مجھے امی چاہیے'),
  (['i', 'want', 'more', 'bread'], 'مجھے اور روٹی چاہیے'),
  (['i', 'want', 'big', 'ball'], 'مجھے بڑی گیند چاہیے'),
  (['i', 'want', 'some', 'rice'], 'مجھے تھوڑے چاول چاہیے'),
  (['i', 'want', 'mine', 'bag'], 'مجھے اپنا بستہ چاہیے'),
  (['i', 'want', 'that', 'ball'], 'مجھے وہ والی گیند چاہیے'),
  (['i', 'not', 'want', 'eat', 'bread'], 'مجھے روٹی نہیں کھانی'),
  (['i', 'not', 'want', 'sleep'], 'مجھے نہیں سونا'),
  (['i', 'not', 'want', 'go', 'school'], 'مجھے اسکول نہیں جانا'),
  (['want', 'milk'], 'دودھ چاہیے'),
  (['mom', 'want', 'water'], 'امی پانی چاہیے'),
  (['he', 'want', 'water'], 'اسے پانی چاہیے'),
  (['they', 'want', 'play'], 'ان لوگوں کو کھیلنا ہے'),
  (['i', 'like', 'mom'], 'مجھے امی پسند ہیں'),
  (['i', 'like', 'grapes'], 'مجھے انگور پسند ہیں'),
  (['i', 'like', 'go', 'park'], 'مجھے پارک جانا پسند ہے'),
  (['i', 'not', 'like', 'milk'], 'مجھے دودھ پسند نہیں'),
  (['i', 'not', 'hungry'], 'مجھے بھوک نہیں لگی'),
  (['i', 'not', 'tired'], 'مجھے تھکن نہیں ہو رہی'),
  (['he', 'hungry'], 'اسے بھوک لگی ہے'),
  (['i', 'happy'], 'میں خوش ہوں'),
  (['i', 'not', 'happy'], 'میں خوش نہیں ہوں'),
  (['mom', 'happy'], 'امی خوش ہیں'),
  (['he', 'sad'], 'وہ اداس ہے'),
  (['i', 'angry'], 'مجھے غصہ ہے'),
  (['i', 'not', 'angry'], 'مجھے غصہ نہیں ہے'),
  (['i', 'cold'], 'میں ٹھنڈا'),
  (['i', 'good'], 'میں اچھا ہوں'),
  (['i', 'frustrated'], 'میں تنگ آ گیا ہوں'),
  (['he', 'bored'], 'وہ بور ہو رہا ہے'),
  (['i', 'sick'], 'میری طبیعت خراب ہے'),
  (['he', 'sick'], 'اس کی طبیعت خراب ہے'),
  (['you', 'good', 'boy'], 'آپ اچھے لڑکے ہیں'),
  (['head', 'hurts'], 'میرے سر میں درد ہو رہا ہے'),
  (['eye', 'hurts'], 'میری آنکھ میں درد ہو رہا ہے'),
  (['he', 'head', 'hurts'], 'اس کے سر میں درد ہو رہا ہے'),
  (['where', 'ball'], 'گیند کہاں ہے'),
  (['where', 'toys'], 'کھلونے کہاں ہیں'),
  (['where', 'mine', 'book'], 'میری کتاب کہاں ہے'),
  (['where', 'we', 'go'], 'ہم کہاں جا رہے ہیں'),
  (['who', 'that'], 'وہ کون ہے'),
  (['who', 'there'], 'وہاں کون ہے'),
  (['what', 'that'], 'وہ کیا ہے'),
  (['what', 'you', 'want'], 'آپ کو کیا چاہیے'),
  (['what', 'you', 'want', 'eat'], 'آپ کو کیا کھانا ہے'),
  (['why', 'you', 'sad'], 'آپ اداس کیوں ہیں'),
  (['when', 'eid'], 'عید کب ہے'),
  (['when', 'we', 'go', 'park'], 'ہم پارک کب جائیں گے'),
  (['when', 'i', 'go', 'house'], 'میں گھر کب جاؤں گا'),
  (['i', 'can', 'swim'], 'میں تیر سکتا ہوں'),
  (['i', 'can', 'not', 'swim'], 'میں تیر نہیں سکتا'),
  (['can', 'i', 'go', 'park'], 'کیا میں پارک جا سکتا ہوں'),
  (['can', 'i', 'water'], 'کیا مجھے پانی مل سکتا ہے'),
  (['can', 'i', 'ice-cream'], 'کیا مجھے آئس کریم مل سکتی ہے'),
  (['can', 'you', 'help'], 'کیا آپ میری مدد کر سکتے ہیں'),
  (['open', 'bag'], 'بستہ کھولو'),
  (['stop', 'car'], 'گاڑی روکو'),
  (['stop', 'music'], 'گانا بند کرو'),
  (['help', 'homework'], 'ہوم ورک میں مدد کریں'),
  (['not', 'stop'], 'مت رکو'),
  (['ball', 'mine'], 'گیند میری ہے'),
  (['mine', 'toys'], 'میرے کھلونے'),
  (['tea', 'hot'], 'چائے گرم ہے'),
  (['toys', 'good'], 'کھلونے اچھے ہیں'),
  (['i', 'love', 'you'], 'مجھے آپ سے پیار ہے'),
  (['play', 'with', 'friend'], 'کھیلنا دوست کے ساتھ'),
];

/// The same tiles tapped by a girl.
const _urGirl = <(List<String>, String)>[
  (['i', 'can', 'swim'], 'میں تیر سکتی ہوں'),
  (['i', 'can', 'not', 'swim'], 'میں تیر نہیں سکتی'),
  (['can', 'i', 'go', 'park'], 'کیا میں پارک جا سکتی ہوں'),
  (['i', 'bored'], 'میں بور ہو رہی ہوں'),
  (['i', 'not', 'bored'], 'میں بور نہیں ہو رہی'),
  (['i', 'frustrated'], 'میں تنگ آ گئی ہوں'),
  (['i', 'good'], 'میں اچھی ہوں'),
  (['when', 'i', 'go', 'house'], 'میں گھر کب جاؤں گی'),
];

void main() {
  final vocab = CoreVocab.fromJson(_read('assets/board/core_board.json'));

  void goldens(
    String lang,
    List<(List<String>, String)> pairs, {
    ChildGender gender = ChildGender.boy,
  }) {
    final rules = FillRuleSet.fromJson(_read('assets/fill/$lang.json'));
    for (final (ids, expected) in pairs) {
      final tokens = [
        for (final word in ids.map((id) => vocab.word(id)!))
          FillToken(
            id: word.id,
            label: word.label(lang, gender),
            type: word.type,
          ),
      ];
      expect(
        fillWithRules(tokens, rules, female: gender == ChildGender.girl),
        expected,
        reason: ids.join(' '),
      );
    }
  }

  test('english goldens', () => goldens('en', _en));
  test('urdu goldens', () => goldens('ur', _ur));
  test(
    'urdu goldens for a girl',
    () => goldens('ur', _urGirl, gender: ChildGender.girl),
  );

  test('both lists have at least 30 pairs', () {
    expect(_en.length, greaterThanOrEqualTo(30));
    expect(_ur.length, greaterThanOrEqualTo(30));
  });

  test('rule files only name things that exist', () {
    for (final lang in ['en', 'ur']) {
      final json = _read('assets/fill/$lang.json');
      final sets = json['sets'] as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in sets.entries) {
        for (final id in value as List) {
          expect(
            vocab.word(id as String),
            isNotNull,
            reason: '$lang #$key $id',
          );
        }
      }
      for (final rule in json['rules'] as List) {
        final match = (rule['match'] as List).cast<String>();
        for (final m in match) {
          final exists = switch (m[0]) {
            '@' => WordType.values.asNameMap().containsKey(m.substring(1)),
            '#' => sets.containsKey(m.substring(1)),
            _ => vocab.word(m) != null,
          };
          expect(exists, isTrue, reason: '$lang $m in $rule');
        }
        final say = rule['say'];
        for (final text in say is Map ? say.values : [say]) {
          for (final ref in RegExp(r'\$(\d+)').allMatches(text as String)) {
            expect(
              int.parse(ref[1]!),
              inInclusiveRange(1, match.length),
              reason: '$lang $rule',
            );
          }
        }
      }
    }
  });
}
