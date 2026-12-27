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
  (['i', 'want', 'go'], 'I want to go'),
  (['i', 'want', 'go', 'house'], 'I want to go home'),
  (['i', 'want', 'go', 'school'], 'I want to go to school'),
  (['i', 'want', 'go', 'outside'], 'I want to go outside'),
  (['we', 'want', 'play', 'toys'], 'we want to play with toys'),
  (['i', 'want', 'play', 'with', 'mom'], 'I want to play with mom'),
  (['i', 'want', 'drink', 'water'], 'I want to drink water'),
  (['i', 'want', 'read', 'book'], 'I want to read a book'),
  (['i', 'want', 'apple'], 'I want an apple'),
  (['i', 'want', 'banana'], 'I want a banana'),
  (['i', 'want', 'tablet'], 'I want the tablet'),
  (['i', 'want', 'help'], 'I want help'),
  (['i', 'want', 'hug'], 'I want a hug'),
  (['i', 'want', 'big', 'ball'], 'I want a big ball'),
  (['i', 'want', 'mine', 'ball'], 'I want my ball'),
  (['i', 'want', 'apple', 'please'], 'I want an apple please'),
  (['want', 'go', 'park'], 'want to go to the park'),
  (['he', 'want', 'water'], 'he wants water'),
  (['he', 'want', 'go', 'park'], 'he wants to go to the park'),
  (['he', 'not', 'want', 'eat'], 'he does not want to eat'),
  (['i', 'not', 'want', 'go', 'school'], 'I do not want to go to school'),
  (['i', 'like', 'apple'], 'I like apples'),
  (['i', 'like', 'eat', 'banana'], 'I like to eat bananas'),
  (['she', 'like', 'park'], 'she likes the park'),
  (['i', 'not', 'like', 'that'], 'I do not like that'),
  (['can', 'i', 'go', 'park'], 'can I go to the park'),
  (['can', 'i', 'water'], 'can I have water'),
  (['can', 'i', 'apple'], 'can I have an apple'),
  (['can', 'i', 'more', 'water'], 'can I have more water'),
  (['can', 'you', 'open', 'bottle'], 'can you open the bottle'),
  (['i', 'can', 'not', 'swim'], 'I cannot swim'),
  (['i', 'can', 'go', 'park'], 'I can go to the park'),
  (['i', 'not', 'hungry'], 'I am not hungry'),
  (['i', 'sick'], 'I feel sick'),
  (['he', 'sick'], 'he feels sick'),
  (['i', 'little', 'tired'], 'I am a little tired'),
  (['i', 'hungry', 'now'], 'I am hungry now'),
  (['mom', 'i', 'hungry'], 'mom I am hungry'),
  (['mom', 'happy'], 'mom is happy'),
  (['baby', 'not', 'happy'], 'the baby is not happy'),
  (['why', 'you', 'sad'], 'why are you sad'),
  (['head', 'hurts'], 'my head hurts'),
  (['teeth', 'hurts'], 'my teeth hurt'),
  (['mine', 'turn'], 'my turn'),
  (['mine', 'toys'], 'my toys'),
  (['ball', 'mine'], 'the ball is mine'),
  (['that', 'mine'], 'that is mine'),
  (['tea', 'hot'], 'the tea is hot'),
  (['toys', 'big'], 'the toys are big'),
  (['tv', 'too-loud'], 'the TV is too loud'),
  (['that', 'not', 'yummy'], 'that is not tasty'),
  (['where', 'ball'], 'where is the ball'),
  (['where', 'toys'], 'where are the toys'),
  (['where', 'mine', 'bag'], 'where is my bag'),
  (['where', 'you'], 'where are you'),
  (['who', 'that'], 'who is that'),
  (['what', 'that'], 'what is that'),
  (['what', 'you', 'want'], 'what do you want'),
  (['what', 'you', 'want', 'eat'], 'what do you want to eat'),
  (['what', 'in', 'bag'], 'what is in the bag'),
  (['when', 'eid'], 'when is Eid'),
  (['when', 'we', 'go', 'park'], 'when do we go to the park'),
  (['look', 'ball'], 'look at the ball'),
  (['stop', 'music'], 'stop the music'),
  (['go', 'park'], 'go to the park'),
  (['open', 'bottle', 'please'], 'open the bottle please'),
  (['mom', 'open', 'bottle'], 'mom open the bottle'),
  (['mom', 'i', 'want', 'go', 'park'], 'mom I want to go to the park'),
  (['please', 'open', 'bottle'], 'please open the bottle'),
  (['help', 'open', 'bottle'], 'help me open the bottle'),
  (['i', 'want', 'go', 'park', 'now'], 'I want to go to the park now'),
  (['play', 'with', 'i'], 'play with me'),
  (['i', 'good', 'boy'], 'I am a good boy'),
  (['ball', 'not', 'mine'], 'the ball is not mine'),
  (['that', 'mine', 'ball'], 'that is my ball'),
  (['i', 'not', 'like', 'school'], 'I do not like school'),
  (['you', 'want', 'apple'], 'you want an apple'),
  (['put', 'toys', 'in', 'bag'], 'put the toys in the bag'),
  (['more', 'biscuit'], 'more biscuits'),
  (['i', 'love', 'you'], 'I love you'),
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
  (['i', 'want', 'go'], 'مجھے جانا ہے'),
  (['i', 'want', 'sleep'], 'مجھے سونا ہے'),
  (['i', 'want', 'draw'], 'مجھے ڈرائنگ کرنی ہے'),
  (['i', 'want', 'wash-hands'], 'مجھے ہاتھ دھونے ہیں'),
  (['i', 'want', 'go', 'shop'], 'مجھے دکان پر جانا ہے'),
  (['i', 'want', 'go', 'bedroom'], 'مجھے کمرے میں جانا ہے'),
  (['i', 'want', 'go', 'doctor'], 'مجھے ڈاکٹر کے پاس جانا ہے'),
  (['i', 'want', 'go', 'outside'], 'مجھے باہر جانا ہے'),
  (['i', 'want', 'go', 'play'], 'مجھے کھیلنے جانا ہے'),
  (['i', 'want', 'go', 'park', 'now'], 'مجھے ابھی پارک جانا ہے'),
  (['i', 'want', 'water'], 'مجھے پانی چاہیے'),
  (['i', 'want', 'water', 'please'], 'مجھے پانی چاہیے پلیز'),
  (['i', 'want', 'help'], 'مجھے مدد چاہیے'),
  (['i', 'want', 'more', 'bread'], 'مجھے اور روٹی چاہیے'),
  (['i', 'want', 'some', 'rice'], 'مجھے تھوڑے چاول چاہیے'),
  (['i', 'want', 'big', 'ball'], 'مجھے بڑی گیند چاہیے'),
  (['i', 'want', 'mine', 'bag'], 'مجھے اپنا بستہ چاہیے'),
  (['he', 'want', 'mine', 'bag'], 'اسے میرا بستہ چاہیے'),
  (['i', 'want', 'eat', 'bread'], 'مجھے روٹی کھانی ہے'),
  (['i', 'want', 'eat', 'rice'], 'مجھے چاول کھانے ہیں'),
  (['i', 'want', 'eat', 'breakfast'], 'مجھے ناشتہ کرنا ہے'),
  (['i', 'want', 'drink', 'tea'], 'مجھے چائے پینی ہے'),
  (['i', 'want', 'play', 'toys'], 'مجھے کھلونوں سے کھیلنا ہے'),
  (['i', 'want', 'play', 'cricket'], 'مجھے کرکٹ کھیلنی ہے'),
  (['i', 'want', 'play', 'with', 'friend'], 'مجھے دوست کے ساتھ کھیلنا ہے'),
  (['i', 'want', 'read', 'book'], 'مجھے کتاب پڑھنی ہے'),
  (['i', 'want', 'get', 'toys'], 'مجھے کھلونے لینے ہیں'),
  (['i', 'want', 'open', 'bottle'], 'مجھے بوتل کھولنی ہے'),
  (['i', 'want', 'stop', 'music'], 'مجھے گانا بند کرنا ہے'),
  (['i', 'not', 'want', 'eat', 'bread'], 'مجھے روٹی نہیں کھانی'),
  (['i', 'not', 'want', 'sleep'], 'مجھے نہیں سونا'),
  (['i', 'not', 'want', 'go', 'school'], 'مجھے اسکول نہیں جانا'),
  (['want', 'milk'], 'دودھ چاہیے'),
  (['want', 'go', 'park'], 'پارک جانا ہے'),
  (['he', 'want', 'water'], 'اسے پانی چاہیے'),
  (['they', 'want', 'play'], 'ان لوگوں کو کھیلنا ہے'),
  (['i', 'like', 'mom'], 'مجھے امی پسند ہیں'),
  (['i', 'like', 'grapes'], 'مجھے انگور پسند ہیں'),
  (['i', 'like', 'go', 'park'], 'مجھے پارک جانا پسند ہے'),
  (['i', 'not', 'like', 'milk'], 'مجھے دودھ پسند نہیں'),
  (['i', 'like', 'mine', 'toys'], 'مجھے اپنے کھلونے پسند ہیں'),
  (['i', 'not', 'hungry'], 'مجھے بھوک نہیں لگی'),
  (['i', 'happy'], 'میں خوش ہوں'),
  (['i', 'not', 'happy'], 'میں خوش نہیں ہوں'),
  (['i', 'angry'], 'مجھے غصہ ہے'),
  (['i', 'good'], 'میں اچھا ہوں'),
  (['i', 'frustrated'], 'میں تنگ آ گیا ہوں'),
  (['i', 'sick'], 'میری طبیعت خراب ہے'),
  (['he', 'bored'], 'وہ بور ہو رہا ہے'),
  (['she', 'bored'], 'وہ بور ہو رہی ہے'),
  (['mom', 'i', 'hungry'], 'امی مجھے بھوک لگی ہے'),
  (['mom', 'happy'], 'امی خوش ہیں'),
  (['baby', 'happy'], 'بے بی خوش ہے'),
  (['i', 'good', 'boy'], 'میں اچھا لڑکا ہوں'),
  (['why', 'you', 'sad'], 'آپ اداس کیوں ہیں'),
  (['head', 'hurts'], 'سر میں درد ہو رہا ہے'),
  (['mine', 'eye', 'hurts'], 'میری آنکھ میں درد ہو رہا ہے'),
  (['mine', 'book'], 'میری کتاب'),
  (['ball', 'mine'], 'گیند میری ہے'),
  (['toys', 'mine'], 'کھلونے میرے ہیں'),
  (['tea', 'hot'], 'چائے گرم ہے'),
  (['tea', 'cold'], 'چائے ٹھنڈی ہے'),
  (['where', 'ball'], 'گیند کہاں ہے'),
  (['where', 'toys'], 'کھلونے کہاں ہیں'),
  (['where', 'mine', 'book'], 'میری کتاب کہاں ہے'),
  (['who', 'that'], 'وہ کون ہے'),
  (['what', 'that'], 'وہ کیا ہے'),
  (['what', 'you', 'want'], 'آپ کو کیا چاہیے'),
  (['what', 'you', 'want', 'eat'], 'آپ کو کیا کھانا ہے'),
  (['when', 'eid'], 'عید کب ہے'),
  (['i', 'can', 'swim'], 'میں تیر سکتا ہوں'),
  (['i', 'can', 'not', 'swim'], 'میں تیر نہیں سکتا'),
  (['can', 'i', 'go', 'park'], 'کیا میں پارک جا سکتا ہوں'),
  (['can', 'i', 'eat', 'bread'], 'کیا میں روٹی کھا سکتا ہوں'),
  (['can', 'i', 'water'], 'کیا مجھے پانی مل سکتا ہے'),
  (['can', 'i', 'tea'], 'کیا مجھے چائے مل سکتی ہے'),
  (['can', 'i', 'toys'], 'کیا مجھے کھلونے مل سکتے ہیں'),
  (['can', 'you', 'help'], 'کیا آپ میری مدد کر سکتے ہیں'),
  (['can', 'you', 'open', 'bottle'], 'کیا آپ بوتل کھول سکتے ہیں'),
  (['stop', 'car'], 'گاڑی روکو'),
  (['stop', 'music'], 'گانا بند کرو'),
  (['help', 'homework'], 'ہوم ورک میں مدد کریں'),
  (['i', 'love', 'you'], 'مجھے آپ سے پیار ہے'),
  (['mom', 'i', 'want', 'go', 'park'], 'امی مجھے پارک جانا ہے'),
  (['mom', 'i', 'want', 'water'], 'امی مجھے پانی چاہیے'),
  (['mom', 'i', 'sick'], 'امی میری طبیعت خراب ہے'),
  (['mom', 'open', 'bottle'], 'امی بوتل کھولو'),
  (['please', 'open', 'bottle'], 'پلیز بوتل کھولو'),
  (['open', 'bottle', 'please'], 'بوتل کھولو پلیز'),
  (['look', 'ball'], 'گیند دیکھو'),
  (['i', 'not', 'sick'], 'میری طبیعت خراب نہیں ہے'),
  (['i', 'can', 'not', 'go', 'park'], 'میں پارک نہیں جا سکتا'),
  (['can', 'i', 'more', 'bread'], 'کیا مجھے اور روٹی مل سکتی ہے'),
  (['can', 'you', 'stop', 'music'], 'کیا آپ گانا بند کر سکتے ہیں'),
  (['bag', 'not', 'mine'], 'بستہ میرا نہیں ہے'),
  (['that', 'mine', 'ball'], 'وہ میری گیند ہے'),
  (['i', 'want', 'that', 'ball'], 'مجھے وہ والی گیند چاہیے'),
  (['i', 'not', 'want', 'mine', 'ball'], 'مجھے اپنی گیند نہیں چاہیے'),
  (['he', 'not', 'want', 'water'], 'اسے پانی نہیں چاہیے'),
  (['he', 'like', 'go', 'park'], 'اسے پارک جانا پسند ہے'),
  (['mine', 'dad'], 'میرے ابو'),
  (['what', 'in', 'bag'], 'بستے میں کیا ہے'),
  (['toys', 'big'], 'کھلونے بڑے ہیں'),
];

/// The same tiles tapped by a girl.
const _urGirl = <(List<String>, String)>[
  (['i', 'can', 'swim'], 'میں تیر سکتی ہوں'),
  (['i', 'can', 'not', 'swim'], 'میں تیر نہیں سکتی'),
  (['can', 'i', 'sleep'], 'کیا میں سو سکتی ہوں'),
  (['can', 'i', 'go', 'park'], 'کیا میں پارک جا سکتی ہوں'),
  (['can', 'i', 'go', 'shop'], 'کیا میں دکان پر جا سکتی ہوں'),
  (['can', 'i', 'eat', 'bread'], 'کیا میں روٹی کھا سکتی ہوں'),
  (['can', 'i', 'drink', 'water'], 'کیا میں پانی پی سکتی ہوں'),
  (['can', 'i', 'play', 'outside'], 'کیا میں باہر کھیل سکتی ہوں'),
  (['i', 'can', 'go', 'park'], 'میں پارک جا سکتی ہوں'),
  (['i', 'good'], 'میں اچھی ہوں'),
  (['i', 'big'], 'میں بڑی ہوں'),
  (['i', 'little'], 'میں چھوٹی ہوں'),
  (['i', 'frustrated'], 'میں تنگ آ گئی ہوں'),
  (['i', 'good', 'girl'], 'میں اچھی لڑکی ہوں'),
  (['i', 'bored'], 'میں بور ہو رہی ہوں'),
  (['i', 'not', 'bored'], 'میں بور نہیں ہو رہی'),
  (['he', 'bored'], 'وہ بور ہو رہا ہے'),
];

/// Sentences the first, chained rules got wrong.
const _enRegressions = <(List<String>, String)>[
  (['mom', 'not', 'want', 'water'], 'mom not want water'),
  (['dad', 'not', 'like', 'milk'], 'dad not like milk'),
  (['car', 'not', 'go'], 'car not go'),
  (['can', 'i', 'not', 'go', 'school'], 'can I not go school'),
  (['why', 'i', 'can', 'not', 'go'], 'why I can not go'),
  (['why', 'not', 'go'], 'why not go'),
  (['mom', 'sick'], 'mom I feel sick'),
  (['i', 'not', 'hurts'], 'I not it hurts'),
  (['mine', 'head', 'not', 'hurts'], 'my head does not hurt'),
  (['mom', 'good', 'night'], 'mom good night'),
  (['i', 'good', 'morning'], 'I good morning'),
  (['mom', 'big', 'hug'], 'mom big hug'),
  (['i', 'little', 'more'], 'I little more'),
  (['mom', 'little', 'help'], 'mom little help me'),
  (['mom', 'hungry'], 'mom hungry'),
  (['dad', 'scared'], 'dad scared'),
  (['mom', 'all-done'], 'mom all done'),
  (['mom', 'little', 'hungry'], 'mom little hungry'),
  (['mom', 'not', 'hungry'], 'mom not hungry'),
  (['mine', 'mom', 'not', 'hungry'], 'mine mom not hungry'),
  (['why', 'mom', 'not', 'happy', 'more'], 'why mom not happy more'),
  (['i', 'little', 'hot', 'tea'], 'I little hot tea'),
  (['i', 'sad', 'not', 'want', 'school'], 'I sad not want school'),
  (['i', 'want', 'park'], 'I want park'),
  (['can', 'i', 'toilet'], 'can I toilet'),
  (['where', 'friend', 'toys'], 'where friend toys'),
  (['i', 'want', 'mom', 'water'], 'I want mom water'),
  (['he', 'want', 'she', 'ball'], 'he want she ball'),
  (['i', 'hurts', 'mom'], 'I it hurts mom'),
  (['baby', 'head', 'hurts'], 'baby head it hurts'),
  (['where', 'mom', 'go'], 'where mom go'),
  (['he', 'good', 'boy'], 'he is a good boy'),
  (['she', 'good', 'girl'], 'she is a good girl'),
  (['he', 'like', 'mine', 'ball'], 'he likes my ball'),
  (['i', 'want', 'stop', 'car'], 'I want to stop the car'),
];

const _urRegressions = <(List<String>, String)>[
  (['mom', 'not', 'want', 'water'], 'امی نہیں چاہیے پانی'),
  (['dad', 'not', 'like', 'milk'], 'ابو نہیں پسند دودھ'),
  (['car', 'not', 'go'], 'گاڑی نہیں جانا'),
  (['can', 'i', 'not', 'go', 'school'], 'سکتا ہوں میں نہیں جانا اسکول'),
  (['why', 'i', 'can', 'not', 'go'], 'کیوں میں سکتا ہوں نہیں جانا'),
  (['why', 'not', 'go'], 'کیوں نہیں جانا'),
  (['mom', 'sick'], 'امی طبیعت خراب ہے'),
  (['i', 'not', 'hurts'], 'میں نہیں درد ہو رہا ہے'),
  (['mine', 'head', 'not', 'hurts'], 'میرے سر میں درد نہیں ہو رہا'),
  (['mom', 'good', 'night'], 'امی اچھا رات'),
  (['i', 'good', 'morning'], 'میں اچھا صبح'),
  (['mom', 'big', 'hug'], 'امی بڑا جپھی'),
  (['i', 'little', 'more'], 'میں چھوٹا اور'),
  (['mom', 'little', 'help'], 'امی چھوٹا مدد کریں'),
  (['mom', 'hungry'], 'امی بھوک لگی ہے'),
  (['dad', 'scared'], 'ابو ڈر لگ رہا ہے'),
  (['mom', 'all-done'], 'امی ہو گیا'),
  (['mom', 'little', 'hungry'], 'امی چھوٹا بھوک لگی ہے'),
  (['mom', 'not', 'hungry'], 'امی نہیں بھوک لگی ہے'),
  (['mine', 'mom', 'not', 'hungry'], 'میرا امی نہیں بھوک لگی ہے'),
  (['why', 'mom', 'not', 'happy', 'more'], 'کیوں امی نہیں خوش اور'),
  (['i', 'little', 'hot', 'tea'], 'میں چھوٹا گرم چائے'),
  (['i', 'sad', 'not', 'want', 'school'], 'میں اداس نہیں چاہیے اسکول'),
  (['i', 'want', 'park'], 'میں چاہیے پارک'),
  (['can', 'i', 'toilet'], 'سکتا ہوں میں ٹوائلٹ'),
  (['where', 'friend', 'toys'], 'کہاں دوست کھلونے'),
  (['i', 'want', 'mom', 'water'], 'میں چاہیے امی پانی'),
  (['he', 'want', 'she', 'ball'], 'وہ چاہیے وہ گیند'),
  (['i', 'hurts', 'mom'], 'میں درد ہو رہا ہے امی'),
  (['baby', 'head', 'hurts'], 'بے بی سر درد ہو رہا ہے'),
  (['where', 'mom', 'go'], 'کہاں امی جانا'),
  (['he', 'good', 'boy'], 'وہ اچھا لڑکا ہے'),
  (['she', 'good', 'girl'], 'وہ اچھی لڑکی ہے'),
  (['he', 'like', 'mine', 'ball'], 'اسے میری گیند پسند ہے'),
  (['i', 'want', 'stop', 'car'], 'مجھے گاڑی روکنی ہے'),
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

  test('english regressions', () => goldens('en', _enRegressions));
  test('urdu regressions', () => goldens('ur', _urRegressions));

  test('both lists have at least 30 pairs', () {
    expect(_en.length, greaterThanOrEqualTo(30));
    expect(_ur.length, greaterThanOrEqualTo(30));
    expect(_urGirl.length, greaterThanOrEqualTo(12));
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
          final said = {
            for (final ref in RegExp(r'\$(\d+)').allMatches(text as String))
              int.parse(ref[1]!),
          };
          for (final k in said) {
            expect(k, inInclusiveRange(1, match.length), reason: '$lang $rule');
          }
          // Else the sentence drops whichever word the matcher let in.
          for (final (i, m) in match.indexed) {
            if (m[0] == '#' || m[0] == '@') {
              expect(said, contains(i + 1), reason: '$lang $rule');
            }
          }
        }
      }
    }
  });
}
