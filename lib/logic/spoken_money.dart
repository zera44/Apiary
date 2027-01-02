import 'round_speech.dart' show spokenWords;
import 'spoken_numbers.dart';

/// «Цукор тисяча двісті» -> 1200, категорія «Корми», коментар «Цукор». Порядок слів вільний.
class SpokenMoney {
  /// Сума; null - суми не почули.
  final double? amount;

  /// Номер категорії в переданому списку; null - не впізнали.
  final int? category;

  /// Сказане без суми й слів-зв'язок: піде в коментар, якщо це не сама назва категорії.
  final String note;
  const SpokenMoney({this.amount, this.category, this.note = ''});
}

/// Слова, за якими впізнають типову категорію, хоч її назви й не сказали.
const _hints = <String, List<String>>{
  'корм': ['цукор', 'цукру', 'канді', 'сироп', 'корм', 'підгодів', 'пилок', 'борошно'],
  'лік': ['лік', 'апістан', 'бісанар', 'байварол', 'варатом', 'варросан', 'варроа', 'кислот', 'смужк', 'обробк'],
  'рамк': ['рамк', 'рамок', 'вощин', 'дріт', 'дроту', 'корпус', 'вулик', 'фарб'],
  'дорог': ['дорог', 'бензин', 'пальне', 'пального', 'дизел', 'соляр', 'газ', 'таксі', 'автобус', 'квиток'],
  'ремонт': ['ремонт', 'інструмент', 'цвях', 'дошк', 'запчаст', 'майст'],
  'мед': ['мед', 'меду', 'медом', 'банк', 'літр'],
};

const _noise = {
  'гривень', 'гривні', 'гривня', 'гривну', 'грн', 'за', 'на', 'і', 'й', 'та', 'в', 'у', 'з', 'по', 'це', 'ще',
  'купив', 'купила', 'купили', 'витратив', 'витратила', 'продав', 'продала', 'продали', 'заплатив', 'заплатила',
  'заробив', 'заробила', 'отримав', 'отримала', 'витрата', 'дохід', 'записати', 'запиши', 'зберегти', 'збережи', 'продаж',
};

bool _numWord(String w) => w.startsWith('тисяч') || spokenToNumber(w, decimal: false) != null;

/// Розібрати сказане; [names] - назви категорій потрібного виду.
SpokenMoney parseMoney(String text, List<String> names) {
  final w = spokenWords(text);
  for (var i = 0; i + 1 < w.length; i++) {
    // «півтори тисячі» - «тисяча п'ятсот»
    if (w[i].startsWith('півтор') && w[i + 1].startsWith('тисяч')) w.replaceRange(i, i + 2, ['тисяча', "п'ятсот"]);
  }
  // найдовший ряд слів-чисел - сума («тисяча двісті п'ятдесят»); однакові - останній («дві банки триста»)
  var from = -1, to = -1;
  for (var i = 0; i < w.length; i++) {
    if (!_numWord(w[i])) continue;
    var j = i + 1;
    while (j < w.length && _numWord(w[j])) {
      j++;
    }
    final more = j + 1 < w.length && w[j] == 'з' && w[j + 1].startsWith('половин');
    if (more) j += 2;
    if (j - i >= to - from) {
      from = i;
      to = j;
    }
    i = j;
  }
  double? amount;
  if (from >= 0) {
    final part = w.sublist(from, to);
    amount = double.tryParse((spokenToNumber(part.join(' ')) ?? '').replaceAll(',', '.'));
  }
  final words = [for (var i = 0; i < w.length; i++) if (i < from || i >= to) w[i]]..removeWhere(_noise.contains);

  int? cat;
  for (var i = 0; i < names.length && cat == null; i++) {
    final stems = [for (final x in spokenWords(names[i])) if (x.length > 2 && !_noise.contains(x)) _stem(x)];
    if (stems.isNotEmpty && stems.every((s) => words.any((x) => x.startsWith(s)))) cat = i;
  }
  for (final e in _hints.entries) {
    if (cat != null) break;
    if (!words.any((x) => e.value.any(x.startsWith))) continue;
    final i = names.indexWhere((n) => spokenWords(n).any((x) => x.startsWith(e.key)));
    if (i >= 0) cat = i;
  }
  final note = words.join(' ');
  final same = cat != null && spokenWords(names[cat]).join(' ') == note;
  return SpokenMoney(
      amount: amount != null && amount > 0 ? amount : null,
      category: cat,
      note: note.isEmpty || same ? '' : note[0].toUpperCase() + note.substring(1));
}

String _stem(String w) => w.substring(0, (w.length <= 4 ? w.length - 1 : w.length - 2).clamp(2, 7));
