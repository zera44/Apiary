import 'package:apiary/data/models.dart';
import 'package:apiary/logic/round_speech.dart';
import 'package:apiary/logic/spoken_money.dart';
import 'package:flutter_test/flutter_test.dart';

/// Обхід голосом: що записується зі сказаного. І витрата голосом.
void main() {
  const queen = Parameter(id: 'q', name: 'Мітка матки', dataType: DataTypes.color, isBase: true, baseType: 'hive', baseKey: 'queen_mark');
  const frames = Parameter(id: 'f', name: 'Кількість вуличок з бджолами', dataType: DataTypes.int_, isBase: true, baseType: 'hive', baseKey: 'bee_frames');
  const honey = Parameter(id: 'h', name: 'Медові рамки', unit: 'шт', dataType: DataTypes.int_);
  const weight = Parameter(id: 'w', name: 'Вага', unit: 'кг', dataType: DataTypes.float_);
  const brood = Parameter(id: 'b', name: 'Розплід', dataType: DataTypes.bool_);
  const temper = Parameter(id: 't', name: 'Характер', dataType: DataTypes.choice, options: ['Спокійний', 'Злий']);
  const all = [queen, frames, honey, weight, brood, temper];
  RoundSaid say(String s, {Map<String, String?> latest = const {}}) => parseRound(s, all, latest: latest);

  group('огляд', () {
    for (final (said, want, cmd) in <(String, Map<String, String>, RoundCommand?)>[
      ('матка є сім вуличок зберегти', {'q': 'Без кольору', 'f': '7'}, RoundCommand.save),
      ('сім вуличок матка є', {'q': 'Без кольору', 'f': '7'}, null),
      ('вуличок сім', {'f': '7'}, null),
      ('матки немає п\'ять вуличок', {'q': 'Немає матки', 'f': '5'}, null),
      ('немає матки', {'q': 'Немає матки'}, null),
      ('без матки', {'q': 'Немає матки'}, null),
      ('матка жовта десять вуличок', {'q': 'Жовтий', 'f': '10'}, null),
      ('синя матка', {'q': 'Синій'}, null),
      ('матка без мітки', {'q': 'Без кольору'}, null),
      ('медові рамки чотири', {'h': '4'}, null),
      ('чотири медові рамки сім вуличок', {'h': '4', 'f': '7'}, null),
      ('сім рамок', {'f': '7'}, null),
      ('вага двадцять три з половиною', {'w': '23,5'}, null),
      ('розплід є', {'b': 'Так'}, null),
      ('розплоду немає', {'b': 'Ні'}, null),
      ('характер злий', {'t': 'Злий'}, null),
      ('Матка є, сім вуличок, медові рамки чотири. Зберегти', {'q': 'Без кольору', 'f': '7', 'h': '4'}, RoundCommand.save),
      // повторили - діє останнє
      ('сім вуличок вісім вуличок', {'f': '8'}, null),
      // «спочатку» стирає сказане раніше
      ('сім вуличок спочатку вісім вуличок', {'f': '8'}, RoundCommand.clear),
      ('дванадцять вуличок', {'f': '12'}, null),
    ]) {
      test('«$said»', () {
        final r = say(said);
        expect(r.values, want);
        expect(r.command, cmd);
        expect(r.lines, hasLength(want.length));
      });
    }

    test('колір не назвали - лишається той, що був; матки не було - без кольору', () {
      expect(say('матка є', latest: {'q': 'Червоний'}).values, {'q': 'Червоний'});
      expect(say('матка є', latest: {'q': 'Немає матки'}).values, {'q': 'Без кольору'});
    });

    for (final s in ['без змін', 'змін немає', 'нічого не змінилось', 'все без змін']) {
      test('«$s» - лише дата огляду', () {
        final r = say(s);
        expect(r.command, RoundCommand.noChange);
        expect(r.values, isEmpty);
      });
    }

    test('команди: пропустити, виправити, закінчити обхід', () {
      expect(say('пропустити').command, RoundCommand.skip);
      expect(say('виправити').command, RoundCommand.fix);
      expect(say('закінчити обхід').command, RoundCommand.finish);
    });

    test('нотатка - усе після слова «нотатка»', () {
      final r = say('сім вуличок нотатка підклав вощину зберегти');
      expect(r.values, {'f': '7'});
      expect(r.note, 'Підклав вощину');
      expect(r.command, RoundCommand.save);
    });

    test('чуже й незрозуміле не записується, а показується як нерозчуте', () {
      final r = say('гудуть сьогодні гарно');
      expect(r.isEmpty, isTrue);
      expect(r.rest, isNotEmpty);
      expect(say('').isEmpty, isTrue);
      expect(say('сім').values, isEmpty, reason: 'число без назви - невідомо чого');
      expect(say('вуличок сім з половиною').values, isEmpty, reason: 'вулички - ціле число');
    });
  });

  group('номер вулика', () {
    const names = ['Вулик 1', 'Вулик 2', 'Вулик 12', 'Лежак 2', 'Вулик 21'];
    test('«дванадцять», «вулик дванадцять», «номер дванадцять»', () {
      for (final s in ['дванадцять', 'вулик дванадцять', 'номер дванадцять', 'вулик номер дванадцять']) {
        expect(matchHive(s, names), [2], reason: s);
      }
      expect(matchHive('двадцять один', names), [4]);
    });
    test('однаковий номер у двох - звичайний вулик; з назвою - той', () {
      expect(matchHive('два', names), [1]);
      expect(matchHive('два', ['Лежак 2', 'Багатокорпусний 2']), [0, 1]);
      expect(matchHive('лежак два', names), [3]);
    });
    test('такого немає - порожньо, але номер почуто', () {
      expect(matchHive('сорок', names), isEmpty);
      expect(saidHiveNumber('сорок'), 40);
      expect(saidHiveNumber('добрий день'), isNull);
    });
  });

  group('витрата голосом', () {
    const cats = ['Корми', 'Ліки', 'Рамки й вощина', 'Дорога', 'Ремонт'];
    for (final (said, sum, cat, note) in <(String, double?, int?, String)>[
      ('цукор вісімсот гривень', 800, 0, 'Цукор'),
      ('вісімсот гривень за цукор', 800, 0, 'Цукор'),
      ('бензин тисяча двісті п\'ятдесят', 1250, 3, 'Бензин'),
      ('дорога триста', 300, 3, ''),
      ('півтори тисячі ремонт', 1500, 4, ''),
      ('апістан', null, 1, 'Апістан'),
      ('п\'ятсот', 500, null, ''),
    ]) {
      test('«$said»', () {
        final r = parseMoney(said, cats);
        expect(r.amount, sum);
        expect(r.category, cat);
        expect(r.note, note);
      });
    }
  });
}
