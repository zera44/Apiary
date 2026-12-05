/// Розбір тексту чека (після розпізнавання) на позиції: товар, кількість, ціна.
///
/// Текст від OCR «брудний», тому розбір поблажливий: пробує кілька типових
/// видів рядка українських чеків і пропускає службові (сума, ПДВ, картка…).
/// Буває два порядки рядків:
///  * назва, а під нею «кількість x ціна [сума]» (супермаркети);
///  * «кількість x ціна», а під нею «назва … сума» (каси кафе, Checkbox тощо).
/// Порядок визначається для всього чека; ціна й кількість звіряються із сумою
/// рядка (вона надрукована великим і читається найнадійніше).
/// Результат завжди показують людині в таблиці, де його можна виправити.
library;

import 'fz2/wrapped_sums.dart';
import 'stock_format.dart';

class ReceiptRow {
  String name;

  /// Кількість (для ваги - дробова).
  double qty;

  /// Одиниця: шт, кг, г, л, мл…
  String unit;

  /// Ціна за одиницю.
  double price;

  ReceiptRow({required this.name, this.qty = 1, this.unit = 'шт', this.price = 0});

  double get total => qty * price;

  @override
  String toString() => 'ReceiptRow($name, $qty $unit x $price)';
}

const _letters = r'A-Za-zА-ЯІЇЄҐа-яіїєґ';
const _number = r'\d+(?:[.,]\d+)?';

/// «2 x 45.50», «2.000 кг х 120,00», «3 шт * 10.00 = 30.00», далі може бути
/// сума, літера податкової групи й дрібне сміття від згинів паперу
/// («1,000 х/112,00 |»).
final _qtyLine = RegExp(
  r'^(?:(?<name>.*?)\s+)?(?<qty>' +
      _number +
      r')\s*(?<unit>шт|кг|г|л|мл|м|уп)?\.?\s*[xх×*][^\d\s]{0,2}\s*(?<price>' +
      _number +
      r')\s*(?:=?\s*(?<sum>\d+[.,]\d{2}))?[^\d\s]*(?:\s+\S{1,4})*\s*$',
  caseSensitive: false,
);

/// «Мед липовий 0.5кг 150.00 А»: назва і сума в кінці.
final _priceLine = RegExp(
  r'^(?<name>.*?[' + _letters + r'].*?)\s+[гГ]?(?<sum>\d+[.,]\d{2})\s*[' + _letters + r']{0,2}$',
);

/// Службові рядки чека - не товари.
final _skip = RegExp(
  r'(пдв|податк|фн(?=\s|$|[.:№])|пн(?=\s|$|[.:№])|чек|каса|касир|готівк|картк|безготів|решта|дякуєм|знижк|'
  r'округл|дата|час(?=\s|$|[.:])|еквайр|термінал|термiнал|рнок|iпн|іпн|(?<![а-яіїєґ])код(?=\s|$|[.:])|номер|тел(?=\s|$|[.:])|'
  r'www|http|фіскал|фiскал|сплачено|повернен|бонус|акція|сума до|вартість|гарантій|епз|платіжн|рнн|термін|'
  r'комісі|нарахован|витрачен|залишок|баланс|акциз|\*{2,}|rrn|auth|visa|master)',
  caseSensitive: false,
);

/// Кінець переліку товарів («СУМА», «Сума!», «РАЗОМ:»…).
final _end = RegExp(r'^([сc][уy][мm][аa]|разом|всього|до сплати|усього|підсумок)(?![а-яіїєґa-z])', caseSensitive: false);

/// Велика літера «О» всередині числа (45.5О, 1О0) - це нуль.
String _fixDigits(String s) => s
    // «1'171,00» - апостроф як роздільник тисяч
    .replaceAllMapped(RegExp(r"(\d)['’ʼ](?=\d{3}(?!\d))"), (m) => m[1]!)
    .replaceAllMapped(
        RegExp(r'(?<=\d)[OО](?=\d)|(?<=\d[.,])[OО]|(?<=\d)[OО](?=[.,]\d)|(?<=\d)[OО](?=\s|$)'), (_) => '0');

double? _num(String? s) {
  if (s == null) return null;
  return double.tryParse(s.replaceAll(',', '.'));
}

/// Кома, крапка, риска чи «|» в кінці рядка - сліди згинів, не текст.
String _trimTail(String s) => s.replaceAll(RegExp(r'[\s,.;:|]+$'), '');

/// Штрихкод усередині назви («НОВИЙ ШТРИХКОД 388343 ПАКЕТ … 4044572626677»):
/// слово «штрихкод» з номером і довгі (10+ цифр) числа - не частина назви.
final _codeInName = RegExp(r'(?:' + _barcodeWord + r'|(?<![а-яіїєґa-z])[ШЩ]\s?[КK])[:\s]*\d{4,}|(?<!\d)\d{10,14}(?!\d)',
    caseSensitive: false);

String _cleanName(String s) {
  var t = s.replaceAll(_codeInName, ' ');
  t = t.replaceAll(RegExp(r'^[\d\s.,)\-–#*№]+(?=[' + _letters + r'])'), ''); // «1. », «12) »
  t = t.replaceAll(RegExp(r'[|_~=«»"“”]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  // окремі символи в кінці («… 75,00 А .», «КИЇВСЬК ї») - сміття, крім одиниці
  // після числа («200/10 г»)
  while (true) {
    final m = RegExp(r'\s(\S)$').firstMatch(t);
    if (m == null || RegExp(r'\d\s\S$').hasMatch(t)) break;
    t = t.substring(0, m.start).trimRight();
  }
  return t.replaceAll(RegExp(r"[\s.,;:'`]+$"), '');
}

/// Хоч одне слово з 3+ літер: рядок схожий на назву, а не на сміття OCR.
bool _hasWord(String s) => RegExp('[$_letters]{3,}').hasMatch(s);

bool _round(double v, int decimals) {
  var k = 1.0;
  for (var i = 0; i < decimals; i++) {
    k *= 10;
  }
  return ((v * k) - (v * k).roundToDouble()).abs() < 1e-6;
}

double _to(double v, int decimals) {
  var k = 1.0;
  for (var i = 0; i < decimals; i++) {
    k *= 10;
  }
  return (v * k).roundToDouble() / k;
}

/// Звірити кількість і ціну з сумою рядка: OCR частіше псує дрібні цифри
/// («1,060 х/12,00» при сумі 112,00), а суму друкують великою.
(double, double) _reconcile(double qty, double price, double? sum) {
  if (sum == null || (qty * price - sum).abs() <= 0.02) return (qty, price);
  if (price > 0) {
    final q = sum / price;
    if (q > 0 && _round(q, 3)) return (_to(q, 3), price);
  }
  final p = sum / qty;
  if (_round(p, 2)) return (qty, _to(p, 2));
  final whole = qty.roundToDouble();
  if (whole > 0 && (qty - whole).abs() < 0.07) return (whole, _to(sum / whole, 2));
  return (qty, price);
}

String _guessUnit(String? unit, double qty) {
  final u = unit?.toLowerCase();
  if (u != null && u.isNotEmpty) return u == 'уп' ? 'упаковка' : u;
  return qty == qty.truncateToDouble() ? 'шт' : 'кг';
}

/// Чи текст здебільшого ВЕЛИКИМИ літерами.
bool _mostlyUpper(String s) {
  var up = 0, all = 0;
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final lo = c.toLowerCase(), hi = c.toUpperCase();
    if (lo == hi) continue; // не літера
    all++;
    if (c == hi) up++;
  }
  return all > 0 && up >= all * 0.6;
}

/// «МОРКВА ПО-КОРЕЙСЬКИ 120Г» → «Морква по-корейськи 120 г».
String _sentenceCase(String s) {
  if (s.isEmpty) return s;
  var t = s.toLowerCase();
  t = t[0].toUpperCase() + t.substring(1);
  return t.replaceAllMapped(RegExp(r'(\d)\s*(кг|г|мл|л)(?![а-яіїєґ])'), (m) => '${m[1]} ${m[2]}');
}

class _Qty {
  final RegExpMatch m;
  final double qty;
  final double price;
  _Qty(this.m, this.qty, this.price);
}

_Qty? _qtyInfo(String line) {
  final m = _qtyLine.firstMatch(line);
  if (m == null) return null;
  // «220х400мм», «12*9*36 СМ» - розмір у назві, а не «кількість x ціна»
  final dim = _dimension.firstMatch(line);
  if (dim != null && m.start < dim.end && dim.start < m.end) return null;
  final qty = _num(m.namedGroup('qty'));
  final price = _num(m.namedGroup('price'));
  if (qty == null || qty <= 0 || price == null) return null;
  return _Qty(m, qty, price);
}

/// Розмір товару: «220х400мм», «30х50см», «12*9*36 СМ», «35*26*51» (три числа без одиниць).
final _dimension = RegExp(
    r'\d+\s*[xхХ×*]\s*\d+\s*[xхХ×*]\s*\d+|\d+\s*[xхХ×*]\s*\d+\s*(?:мм|см|mm|cm)(?![а-яіїєґa-z])',
    caseSensitive: false);

/// Чи «кількість x ціна» друкується ПЕРЕД назвою (назва з сумою - рядком нижче).
bool _qtyFirst(List<String> lines) {
  var first = 0, after = 0;
  for (var i = 0; i < lines.length - 1; i++) {
    final q = _qtyInfo(lines[i]);
    if (q == null || _hasWord(_cleanName(q.m.namedGroup('name') ?? ''))) continue;
    final next = _priceLine.firstMatch(_trimTail(lines[i + 1]));
    if (next != null && _hasWord(_cleanName(next.namedGroup('name')!))) {
      final sum = _num(next.namedGroup('sum'))!;
      final t = q.qty * q.price;
      if ((t - sum).abs() <= 0.02 ||
          (sum > 0 && t / sum > 0.9 && t / sum < 1.1) ||
          q.m.namedGroup('price')!.endsWith(next.namedGroup('sum')!)) {
        first++;
        continue;
      }
    }
    if (i > 0) {
      final prev = lines[i - 1];
      if (_hasWord(prev) &&
          _qtyInfo(prev) == null &&
          _priceLine.firstMatch(prev) == null &&
          !_skip.hasMatch(prev.toLowerCase())) {
        after++;
      }
    }
  }
  return first > after;
}


/// «ШК 4820217000055» / «Штрихкод 2099901024039»: початок позиції в чеках, де
/// кожному товару передує його штрихкод (АТБ, «Вигідна покупка» тощо).
/// OCR псує слово: «Штриход», «ШтриКод», «ШРИК-К0Д».
const _barcodeWord = r'ш[тпнt]?р[иi][хк]{1,2}[\s-]?[кх]?[оo0]д';

/// Скорочення «ШК» вимагає сам код (8+ цифр, OCR може вставити пропуск):
/// «ШК5056» у підвалі чека - не позиція. Повне слово «штрихкод» достатньо саме по собі.
final _barcodeLine = RegExp(
    r'^(?:[ШЩ]\s?[КK](?![а-яіїєґa-z])[:\s]*(?:[\dOОСC]\s?){8}|' + _barcodeWord + r'(?![а-яіїєґa-z])|\d{13}$)',
    caseSensitive: false);

/// «Арт № 138807 Навушники» - артикул перед назвою.
final _articlePrefix = RegExp(r'^арт\.?\s*[^\s\d]{0,2}\d?\s*\d{4,}\s*', caseSensitive: false);

/// Ціна без роздільника в кінці назви («… 8140 А» замість «81,40 А») - сміття.
final _priceJunk = RegExp(r'\s\d{3,6}\s*[A-Za-zА-ЯІЇЄҐа-яіїєґ]?$');

/// «ПІДСУМОК ЛистівкКонвер 54.90 А 96.80»: OCR зливає з позицією сусідній
/// рядок «ПІДСУМОК» (і його суму праворуч).
final _subtotalPrefix = RegExp(r'^підсумок\s+(?=\S*[A-Za-zА-ЯІЇЄҐа-яіїєґ]{3})', caseSensitive: false);
final _mergedSubtotal =
    RegExp(r'^(.*?\d[.,]\d{2}\s*[A-Za-zА-ЯІЇЄҐа-яіїєґ])\s+\d+[.,]\d{2}$');

/// «ШК 2000008480376 Ковбаса 41.90 А»: штрихкод наступної позиції злитий з
/// рядком попередньої.
final _barcodeWithTail =
    RegExp(r'^((?:[ШЩ]\s?[КK]|' + _barcodeWord + r')[:\s]*\d(?:\s?\d){7,13})\s+(\S.*)$', caseSensitive: false);

List<String> _normalizeLines(List<String> lines) {
  final out = <String>[];
  for (var l in lines) {
    l = l.replaceFirst(_subtotalPrefix, '');
    final m = _mergedSubtotal.firstMatch(l);
    if (m != null) l = m.group(1)!;
    final b = _barcodeWithTail.firstMatch(l);
    if (b != null) {
      out.add(b.group(1)!);
      out.add(b.group(2)!);
    } else {
      out.add(l);
    }
  }
  return out;
}

/// Рядок, що закінчується сумою: «… 31,90 А», «… 134,00 А».
final _moneyEnd = RegExp(
    r'^(?<name>.*?)\s*(?<sum>\d+[.,]\s?\d{2})\s*(?:[МM]/\+?|[-+]\s?)?[A-Za-zА-ЯІЇЄҐа-яіїєґ]?\s*(?:грн\.?)?\s*$');

/// «30 Х 4.50 Яйце 135.00 А»: кількість, ціна, назва і сума в одному рядку.
final _qtyNameSum = RegExp(
    r'^(?<q>\d+(?:[.,]\d+)?)\s*[хxХ]\s*\d+[.,]\d{2}\s+(?<n>.*?[' +
        _letters +
        r'].*?)\s+(?<s>\d+[.,]\d{2})\s*(?:[МM]/\+?)?[A-Za-zА-ЯІЇЄҐа-яіїєґ]?$');

/// Службовий кінець назви: «Гарантійний термін 1 рік».
final _nameNoise = RegExp(r'гарантій|термін', caseSensitive: false);

/// Знижка під позицією: «ЗНИЖКА -3,16», «ЦІНА КГ/Л ЗІ ЗНИЖКОЮ 29,32».
final _discountLine = RegExp(r'^(?:зни[а-яіїєґ]{1,2}ка|ціна\s)', caseSensitive: false);

/// Рядок лише із сумою й літерою податкової групи: «556,00 А».
final _bareSum = RegExp(r'^(?<sum>\d+[.,]\d{2})\s*[A-ZА-ЯІЇЄҐ]$');

/// «Ціна після знижки 37,00 А» (Копійочка).
final _afterDiscount = RegExp(r'^ціна\s+після\s+знижк');

/// Саме «ЗНИЖКА -3,16» (без «ціна за кг»).
final _discountOnly = RegExp(r'^зни[а-яіїєґ]{1,2}ка', caseSensitive: false);

/// «СУМА ЗІ ЗНИЖКОЮ 58,64» (OCR часом читає «СНМА»).
final _discountSum = RegExp(r'^[сc][а-яіa-z]{2,3}\s+[зз3][іi]\s', caseSensitive: false);

double? _lastMoney(String l) {
  final all = RegExp(r'(\d+[.,]\s?\d{2})(?!\d)').allMatches(l).toList();
  if (all.isEmpty) return null;
  return _num(all.last.group(1)!.replaceAll(' ', ''));
}

/// Чеки, де кожну позицію відкриває штрихкод: усе між «ШК …» і рядком із сумою
/// - назва (в одному-двох рядках); «2 x 30,90 61,80» - кількість і ціна; під
/// ними може бути знижка. Усе поза такими блоками (реквізити, картка, ПДВ,
/// «Гарантійний термін») - не товар. Порожній список - у чеку немає штрихкодів.
List<ReceiptRow> _barcodeBlocks(List<String> lines) {
  final rows = <ReceiptRow>[];
  bool bc(String l) => _barcodeLine.hasMatch(l);
  for (var i = 0; i < lines.length; i++) {
    if (!bc(lines[i])) continue;
    // «1X 134,00» перед штрихкодом - кількість
    double? qty;
    if (i > 0) {
      final qi = _qtyInfo(lines[i - 1]);
      if (qi != null && !_hasWord(_cleanName(qi.m.namedGroup('name') ?? ''))) qty = qi.qty;
    }
    final name = <String>[];
    double? sum;
    String? unit;
    var j = i + 1;
    for (; j < lines.length; j++) {
      final l = lines[j];
      if (bc(l) || _end.hasMatch(l.toLowerCase())) break;
      // «30 Х 4.50 Яйце 135.00 А» і «2 Х 24.99 Пиво … 49.98»: кількість, ціна, назва, сума
      final qn = _qtyNameSum.firstMatch(l);
      if (qn != null) {
        name.add(_cleanName(qn.namedGroup('n')!));
        qty = _num(qn.namedGroup('q'));
        sum = _num(qn.namedGroup('s'));
        j++;
        break;
      }
      final qi = _qtyInfo(l);
      // «220х400мм» у назві - не кількість: коли кількість уже відома з «1х 7,00»
      // перед штрихкодом, такий рядок мусить мати ще й суму («2 x 30,90 61,80»)
      if (qi != null && (qty == null || qi.m.namedGroup('sum') != null)) {
        final n = _cleanName(qi.m.namedGroup('name') ?? '');
        if (_hasWord(n)) name.add(n);
        qty = qi.qty;
        unit = qi.m.namedGroup('unit');
        sum = _num(qi.m.namedGroup('sum')) ?? qi.qty * qi.price;
        j++;
        break;
      }
      final m = _moneyEnd.firstMatch(l);
      if (m != null) {
        final n = _cleanName(m.namedGroup('name')!.replaceFirst(_articlePrefix, ''));
        if (_hasWord(n) && !_nameNoise.hasMatch(n)) name.add(n);
        sum = _num(m.namedGroup('sum')!.replaceAll(' ', ''));
        j++;
        break;
      }
      if (RegExp(r'^укт\s', caseSensitive: false).hasMatch(l)) continue;
      final n = _cleanName(l.replaceFirst(_articlePrefix, ''));
      if (_hasWord(n)) name.add(n);
    }
    if (sum == null) {
      // назва є, а ціну OCR не прочитав («8100 А» замість «81,40 А») - позиція з
      // невідомою ціною: далі її заповнить підсумок чека
      final t = name.join(' ').replaceAll(_priceJunk, '').trim();
      if (_hasWord(t) && !_nameNoise.hasMatch(t) && !_skip.hasMatch(t.toLowerCase())) {
        rows.add(ReceiptRow(name: _cleanName(t), qty: qty ?? 1, unit: _guessUnit(unit, qty ?? 1), price: 0));
      }
      continue;
    }
    var paid = sum;
    double? discount;
    // знижка: «СУМА ЗІ ЗНИЖКОЮ» - те, що справді заплачено; а коли є лише
    // «ЗНИЖКА -9,40», її віднімаємо від суми позиції
    for (var k = j; k < lines.length && k < j + 4; k++) {
      final l = lines[k];
      final low = l.toLowerCase();
      if (bc(l)) break;
      if (_discountSum.hasMatch(low)) {
        paid = _lastMoney(l) ?? paid;
        discount = null;
        break;
      } else if (_discountOnly.hasMatch(low)) {
        final d = _lastMoney(l);
        if (d != null && d < sum) discount = (discount ?? 0) + d;
      } else if (!_discountLine.hasMatch(low)) {
        break;
      }
    }
    if (discount != null) paid = _to(sum - discount, 2);
    final title = name.join(' ').replaceAll(_priceJunk, '').trim();
    if (!_hasWord(title)) continue;
    final q = (qty == null || qty <= 0) ? 1.0 : qty;
    rows.add(ReceiptRow(
        name: title, qty: q, unit: _guessUnit(unit, q), price: _to(paid / q, 2)));
    // рядки «назва … сума» одразу після блоку, без свого штрихкоду - теж позиції
    // (OCR зсунув штрихкод на сусідній рядок)
    for (var k = j; k < lines.length; k++) {
      final l = lines[k];
      final low = l.toLowerCase();
      if (bc(l) || _end.hasMatch(low)) break;
      if (_discountLine.hasMatch(low) || _discountSum.hasMatch(low)) continue;
      if (_skip.hasMatch(low)) break;
      final m = _moneyEnd.firstMatch(l);
      if (m == null) break;
      final n = _cleanName(m.namedGroup('name')!.replaceFirst(_articlePrefix, ''));
      if (!_hasWord(n) || _nameNoise.hasMatch(n)) break;
      rows.add(ReceiptRow(name: n, price: _num(m.namedGroup('sum')!.replaceAll(' ', ''))!));
    }
  }
  // штрихкод тут не відкриває позицію (інший порядок рядків): хай читає звичайний розбір
  if (rows.length * 2 < lines.where(bc).length) return [];
  return rows;
}

/// «ШТРИХ-КОД 2087375320948» ПІСЛЯ назви (Фудком та подібні каси): позицію
/// закриває штрихкод. Лише повне слово - «ШК» і голі 13 цифр тут не рахуються.
final _barcodeAfterLine = RegExp('^$_barcodeWord(?![а-яіїєґa-z])', caseSensitive: false);

/// «- 33% -43,57 А» - знижка до позиції вище.
final _pctDiscount = RegExp(r'^-\s*\d+\s*%');

/// Чеки, де позицію закриває «ШТРИХ-КОД …» після назви: усе між двома
/// штрихкодами - одна позиція («кількість x ціна», назва в 1-2 рядках, сума
/// з літерою податку); знижка стоїть одразу після штрихкоду. Порядок рядків
/// усередині блоку не важливий: фото з нахилом ставить суму вище за назву.
///
/// Той самий штрихкод у чеках АТБ стоїть ПЕРЕД назвою ([_barcodeBlocks]), тож
/// формат «після» береться лише тоді, коли це видно з країв: перед першим
/// штрихкодом уже є товар із сумою, а після останнього до «СУМА» товарів немає.
/// Порожній список - такого формату в чеку немає.
List<ReceiptRow> _barcodeAfter(List<String> lines) {
  final marks = <int>[
    for (var i = 0; i < lines.length; i++)
      if (_barcodeAfterLine.hasMatch(lines[i])) i
  ];
  if (marks.length < 2) return [];

  bool isDiscount(String l) => _discountOnly.hasMatch(l.toLowerCase()) || _pctDiscount.hasMatch(l);

  // хвіст: після останнього штрихкоду до кінця переліку - лише знижки й службове;
  // сума чи «кількість x ціна» там - це остання позиція формату «штрихкод перед назвою»
  for (var i = marks.last + 1; i < lines.length; i++) {
    final l = lines[i], low = l.toLowerCase();
    if (_end.hasMatch(low)) break;
    if (isDiscount(l) || _skip.hasMatch(low)) continue;
    if (_moneyEnd.hasMatch(l) || _qtyInfo(l) != null) return [];
  }

  // перша позиція починається після останнього службового рядка шапки
  var firstItem = -1;
  for (var i = 0; i < marks.first; i++) {
    final l = lines[i];
    if (_skip.hasMatch(l.toLowerCase())) continue;
    if (_moneyEnd.hasMatch(l) || _qtyInfo(l) != null) {
      firstItem = i;
      break;
    }
  }
  // перед першим штрихкодом немає ні суми, ні «кількість x ціна» - це штрихкод ПЕРЕД назвою
  if (firstItem < 0) return [];
  var from = 0;
  for (var i = 0; i < firstItem; i++) {
    if (_skip.hasMatch(lines[i].toLowerCase())) from = i + 1;
  }
  // і в першої позиції є назва, а не лише «1X 12,00» перед штрихкодом
  if (!lines.sublist(from, marks.first).any((l) => _hasWord(_cleanName(l)))) return [];

  final rows = <ReceiptRow>[];
  for (final m in marks) {
    if (from < m) _afterSegment(lines.sublist(from, m), rows, isDiscount);
    from = m + 1;
  }
  // штрихкодів багато, а позицій майже немає - формат не той
  if (rows.length * 2 < marks.length) return [];
  return rows;
}

void _afterSegment(List<String> seg, List<ReceiptRow> rows, bool Function(String) isDiscount) {
  bool isQty(String l) {
    final q = _qtyInfo(l);
    return q != null && !_hasWord(_cleanName(q.m.namedGroup('name') ?? ''));
  }

  bool isService(String l) => isDiscount(l) || _skip.hasMatch(l.toLowerCase()) || _end.hasMatch(l.toLowerCase());

  var lastSum = -1;
  for (var i = 0; i < seg.length; i++) {
    if (!isQty(seg[i]) && !isService(seg[i]) && _moneyEnd.hasMatch(seg[i])) lastSum = i;
  }

  final parts = <String>[];
  double? qty, qprice, sum;
  String? unit;
  var added = false;

  void close() {
    final s = sum;
    final title = parts.join(' ').trim();
    if (s != null && _hasWord(title)) {
      var q = 1.0, p = s;
      final cq = qty, cp = qprice;
      if (cq != null && cq > 0 && cp != null) {
        final r = _reconcile(cq, cp, s);
        q = r.$1;
        p = r.$2;
      }
      rows.add(ReceiptRow(name: title, qty: q, unit: _guessUnit(unit, q), price: _to(p, 2)));
      added = true;
    }
    parts.clear();
    qty = qprice = sum = null;
    unit = null;
  }

  for (var i = 0; i < seg.length; i++) {
    final l = seg[i];
    if (isDiscount(l)) {
      final d = _lastMoney(l);
      if (d != null && rows.isNotEmpty && rows.last.qty > 0) {
        final r = rows.last;
        r.price = _to((r.qty * r.price - d) / r.qty, 2);
      }
      continue;
    }
    if (isQty(l)) {
      final q = _qtyInfo(l)!;
      qty = q.qty;
      qprice = q.price;
      unit = q.m.namedGroup('unit');
      sum = _num(q.m.namedGroup('sum')) ?? sum;
      continue;
    }
    if (isService(l)) continue;
    final m = _moneyEnd.firstMatch(l);
    if (m != null) {
      final n = _cleanName(m.namedGroup('name')!.replaceFirst(_articlePrefix, ''));
      if (_hasWord(n) && !_nameNoise.hasMatch(n)) parts.add(n);
      sum = _num(m.namedGroup('sum')!.replaceAll(' ', ''));
      if (i != lastSum) close();
      continue;
    }
    // «т», «г» - хвіст назви, що не вмістився в рядок
    if (added && parts.isEmpty && qty == null && RegExp('^[$_letters]{1,2}\\.?\$').hasMatch(l)) {
      rows.last.name = '${rows.last.name} ${l.toLowerCase()}';
      continue;
    }
    final n = _cleanName(l.replaceFirst(_articlePrefix, ''));
    if (_hasWord(n)) parts.add(n);
  }
  close();
}

/// Одна позиція без ціни + відомий підсумок чека: ціна = підсумок мінус решта.
List<ReceiptRow> _fillUnknownPrice(List<ReceiptRow> rows, double? declared) {
  final unknown = rows.where((r) => r.price == 0).toList();
  if (unknown.length != 1 || declared == null) return rows;
  final rest = _to(declared - rows.fold<double>(0, (s, r) => s + r.total), 2);
  if (rest > 0) unknown.single.price = _to(rest / unknown.single.qty, 2);
  return rows;
}

/// Квитанція інтернет-магазину нумізматики НБУ: позиції не в таблиці, а
/// списком «Назва / Кількість, шт N / Ціна продажу, грн X».
List<ReceiptRow> _coinShopRows(String text) {
  if (!RegExp(r'номінал', caseSensitive: false).hasMatch(text) ||
      !RegExp(r'ціна\s+продажу', caseSensitive: false).hasMatch(text)) {
    return [];
  }
  final rows = <ReceiptRow>[];
  String? name;
  var nameDone = false;
  var qty = 1.0;
  for (final raw in text.split('\n')) {
    final l = _fixDigits(raw.trim());
    if (l.isEmpty) continue;
    final start = RegExp(r'^\d{1,2}[.\s]\s*(.+)').firstMatch(l);
    if (start != null && !nameDone && name == null) {
      name = start.group(1)!;
      continue;
    }
    if (name != null && !nameDone) {
      if (RegExp(r'^(метал|номінал|нейз)', caseSensitive: false).hasMatch(l)) {
        nameDone = true;
      } else {
        name = '$name $l';
        continue;
      }
    }
    if (name == null) continue;
    final q = RegExp(r'^кількість,?\s*шт\D*(\d+)', caseSensitive: false).firstMatch(l);
    if (q != null) qty = double.parse(q.group(1)!);
    final pr = RegExp(r'^ціна\s+продажу\D*(\d[\d .]*[.,]\d{2})', caseSensitive: false).firstMatch(l);
    if (pr != null) {
      var ps = pr.group(1)!.replaceAll(' ', '');
      if (ps.contains(',')) ps = ps.replaceAll('.', '');
      final price = _num(ps);
      if (price != null) {
        rows.add(ReceiptRow(
            name: _cleanName(name.replaceAll(RegExp(r'[\s)(\d]+$'), '')),
            qty: qty,
            price: price));
      }
      name = null;
      nameDone = false;
      qty = 1;
    }
  }
  return rows;
}

/// «0,740Х394,00 = 291,56 А», «1,000x54,00 54,00 А»: кількість, ціна, сума.
final _weightLine = RegExp(
    r'(?<q>\d+[.,]\d{3})\s*[хxXХ*]?\s*(?<p>\d+[.,]\d{2})\s*[=0]?\s*(?<s>\d+[.,]\d{2})\s*[A-Za-zА-ЯІЇЄҐа-яіїєґ]?$');

/// Чек, де кожна позиція закінчується рядком «кількість x ціна = сума», а назва
/// (в одному-двох рядках) стоїть над ним (вагові сири тощо).
List<ReceiptRow> _weightRows(List<String> lines) {
  final rows = <ReceiptRow>[];
  final name = <String>[];
  var started = false;
  for (final l in lines) {
    if (!started) {
      if (RegExp(r'^пн(?![а-яіїєґa-z])', caseSensitive: false).hasMatch(l)) started = true;
      continue;
    }
    if (_end.hasMatch(l.toLowerCase())) break;
    final m = _weightLine.firstMatch(l);
    if (m == null) {
      name.add(l);
      continue;
    }
    final prefix = l.substring(0, m.start).trim();
    if (prefix.isNotEmpty) name.add(prefix);
    final qty = _num(m.namedGroup('q'));
    final sum = _num(m.namedGroup('s'));
    final title = _cleanName(name.join(' '));
    final kg = RegExp(r'\(кг\)', caseSensitive: false).hasMatch(title);
    name.clear();
    if (qty == null || sum == null || qty <= 0 || title.isEmpty) continue;
    rows.add(ReceiptRow(
        name: title,
        qty: qty,
        unit: kg ? 'кг' : _guessUnit(null, qty),
        price: _to(sum / qty, 2)));
  }
  return rows;
}

/// «46.73 х 100.90», «43,92 л Х 105,90», «100,90× 35,68 ЛІТР = 3600,11»:
/// літри і ціна літра (порядок різний, але біля літрів стоїть «л»/«літр»).
final _fuelQty = RegExp(
    r'(?<a>\d+[.,]\d{2,3})\s*(?<ua>л(?![а-яіїєґ])|літр[а-яіїєґ]*)?\s*[хxXХ×]{1,2}\s*(?<b>\d+[.,]\d{2,3})\s*(?<ub>л(?![а-яіїєґ])|літр[а-яіїєґ]*)?',
    caseSensitive: false);

/// Чек АЗС (код УКТ ЗЕД 2710…): одна позиція - паливо, літри x ціна літра;
/// знижка на чеку зменшує ціну (підсумок / літри). Усе інше - бонуси, баланс,
/// ПДВ - не товари.
List<ReceiptRow> _fuelRows(List<String> lines, String text) {
  if (!RegExp(r'укт\s*[зз3]\s*ед\W{0,3}\s*2710', caseSensitive: false).hasMatch(text)) return [];
  double? qty;
  double? unitPrice;
  for (var i = 0; i < lines.length; i++) {
    final m = _fuelQty.firstMatch(lines[i]);
    if (m == null) continue;
    final a = _num(m.namedGroup('a'));
    final b = _num(m.namedGroup('b'));
    if (a == null || b == null) continue;
    final secondIsQty = m.namedGroup('ub') != null && m.namedGroup('ua') == null;
    qty = secondIsQty ? b : a;
    unitPrice = secondIsQty ? a : b;
    break;
  }
  if (qty == null || unitPrice == null || qty <= 0) return [];
  final low = text.toLowerCase();
  final String name;
  if (RegExp(r'дп|диз|дизел|energy').hasMatch(low)) {
    name = low.contains('energy') ? 'Дизельне паливо ENERGY' : 'Дизельне паливо';
  } else if (RegExp(r'а-?\s?(9[58]|92|100)').hasMatch(low)) {
    name = 'Бензин ${RegExp(r'а-?\s?(9[58]|92|100)').firstMatch(low)!.group(1)}';
  } else if (RegExp(r'газ').hasMatch(low)) {
    name = 'Автогаз';
  } else {
    name = 'Паливо';
  }
  final product = qty * unitPrice;
  final declared = _declaredTotal(text);
  // знижка: оплачено менше, ніж літри x ціна, - ціну літра рахуємо з підсумку
  final paid = (declared != null && declared > 0 && (declared - product).abs() <= product * 0.2)
      ? declared
      : product;
  return [
    ReceiptRow(name: name, qty: qty, unit: 'л', price: _to(paid / qty, 2)),
  ];
}

/// Розібрати текст чека на позиції. Порожній список - нічого не впізнано.
List<ReceiptRow> _parseOnce(String text, {bool fill = true}) {
  final fuel = _fuelRows(
      text.split(RegExp(r'[\r\n]+')).map((l) => _fixDigits(l.trim())).where((l) => l.isNotEmpty).toList(),
      text);
  if (fuel.isNotEmpty) return fuel;
  final coin = _coinShopRows(text);
  if (coin.isNotEmpty) return coin;
  final np = _novaPoshtaTotal(text);
  if (np != null) return [ReceiptRow(name: 'ДОСТАВКА', qty: 1, unit: 'шт', price: np)];
  final rows = <ReceiptRow>[];
  String? pending; // рядок-назва, чекає на рядок «кількість x ціна»

  final lines = text
      .split(RegExp(r'[\r\n]+'))
      .map((l) => _fixKeywords(_fixDigits(l.replaceAll(' ', ' ').replaceAll(RegExp(r'[ \t]+'), ' ').trim())))
      .where((l) => l.isNotEmpty)
      .toList();
  if (lines.where(_weightLine.hasMatch).length >= 2) {
    final w = _weightRows(lines);
    if (w.length >= 2) return w;
  }
  final norm = _normalizeLines(lines);
  // «ШТРИХ-КОД» після назви (Фудком) - раніше за [_barcodeBlocks]: та читає
  // штрихкод як початок позиції й зсунула б усі назви на одну
  final after = _barcodeAfter(norm);
  if (after.isNotEmpty) return fill ? _fillUnknownPrice(after, _declaredTotal(text)) : after;
  final blocks = _barcodeBlocks(norm);
  if (blocks.isNotEmpty) return fill ? _fillUnknownPrice(blocks, _declaredTotal(text)) : blocks;
  final qtyFirst = _qtyFirst(lines);

  void add(String name, double qty, String? unit, double price) {
    if (!_hasWord(name) || _skip.hasMatch(name.toLowerCase())) return;
    // номери карток і коди з чека (4412 **** 4) не є кількістю та ціною
    if (qty > 999 || price > 100000 || qty * price > 1000000) return;
    rows.add(ReceiptRow(name: name, qty: qty, unit: _guessUnit(unit, qty), price: price));
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final low = line.toLowerCase();
    if (_end.hasMatch(low)) {
      if (rows.isNotEmpty) break;
      pending = null; // «СУМА … ПДВ …» - не товар
      continue;
    }

    final q = _qtyInfo(line);
    if (q != null) {
      var sum = _num(q.m.namedGroup('sum'));
      var name = _cleanName(q.m.namedGroup('name') ?? '');
      if (!_hasWord(name)) {
        if (qtyFirst && i + 1 < lines.length && _hasWord(lines[i + 1]) && _qtyInfo(lines[i + 1]) == null) {
          // назва (і сума) - наступним рядком
          final next = _trimTail(lines[i + 1]);
          final p = _priceLine.firstMatch(next);
          if (p != null) {
            name = _cleanName(p.namedGroup('name')!);
            sum = _num(p.namedGroup('sum'));
          } else {
            name = _cleanName(next);
          }
          i++;
        } else {
          name = pending ?? '';
        }
      }
      pending = null;
      final (qty, price) = _reconcile(q.qty, q.price, sum);
      add(name, qty, q.m.namedGroup('unit'), price);
      continue;
    }

    // «Ціна після знижки 37,00 А»: справжня сума позиції вище, а не ціна до знижки
    if (rows.isNotEmpty && _afterDiscount.hasMatch(low)) {
      final v = _lastMoney(line);
      if (v != null && v > 0) rows.last.price = _to(v / rows.last.qty, 2);
      pending = null;
      continue;
    }

    if (_skip.hasMatch(low)) {
      pending = null;
      continue;
    }

    // перенесений кінець назви («… 200/10» + «г»)
    if (rows.isNotEmpty && pending == null && RegExp('^[$_letters]{1,2}\\.?\$').hasMatch(line)) {
      final last = rows.last;
      final glue = RegExp(r'[\d/]$').hasMatch(last.name) ? '' : ' ';
      last.name = '${last.name}$glue${line.toLowerCase()}';
      continue;
    }

    // ціна окремим рядком під назвою: «Кава Peru 250г» / «556,00 А»
    final bare = _bareSum.firstMatch(line);
    if (bare != null && pending != null && _hasWord(pending)) {
      final sum = _num(bare.namedGroup('sum'));
      if (sum != null && sum > 0) {
        add(pending, 1, null, sum);
        pending = null;
        continue;
      }
    }

    final p = _priceLine.firstMatch(_trimTail(line));
    if (p != null) {
      var name = _cleanName(p.namedGroup('name')!);
      final sum = _num(p.namedGroup('sum'));
      if (!_hasWord(name) && pending != null) name = pending;
      if (_hasWord(name) && sum != null) {
        add(name, 1, null, sum);
        pending = null;
        continue;
      }
    }

    // просто текст: ймовірно, назва товару, а «кількість x ціна» - у наступному рядку
    if (_hasWord(line)) pending = _cleanName(line);
  }

  // чек надруковано ВЕЛИКИМИ - назви звичайним реченням («Морква по-корейськи 120 г»)
  if (rows.isNotEmpty && _mostlyUpper(rows.map((r) => r.name).join(' '))) {
    for (final r in rows) {
      r.name = _sentenceCase(r.name);
    }
  }
  return rows;
}

/// Список у вигляді «Назва 1 шт, 75 грн, сума 75 грн» - по рядку на позицію.
String receiptAsText(List<ReceiptRow> rows) => rows
    .map((r) => '${r.name} ${formatAmount(r.qty)} ${r.unit}, ${formatMoney(r.price)} грн, '
        'сума ${formatMoney(r.total)} грн')
    .join('\n');

/// Службові слова, які OCR найчастіше псує на початку рядка підсумку:
/// «ГОТІВКН», «ЗНИЖКН», «БЕЗГОТВКОВА», «ЗАОКРУПЕННЯ», «СПОАТИ».
const _keyWords = [
  'знижка',
  'сплати',
  'безготівкова',
  'готівка',
  'решта',
  'картка',
  'заокруглення',
  'підсумок',
];

int _editDistance(String a, String b) {
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev.last;
}

/// Виправляє спотворене службове слово на початку рядка («ГОТІВКН» → «ГОТІВКА»).
/// Лише перше слово (або слово після «ДО»), щоб не чіпати назви товарів; слово має
/// відрізнятись від ключового не більше ніж на одну букву (на дві - для довгих).
String _fixKeywords(String line) {
  final m = RegExp(r'^((?:до\s+)?)([A-Za-zА-ЯІЇЄҐа-яіїєґ]{4,})', caseSensitive: false).firstMatch(line);
  if (m == null) return line;
  final word = m.group(2)!;
  final low = word.toLowerCase();
  String? best;
  var bestD = 99;
  for (final k in _keyWords) {
    if (low == k) return line;
    if ((low.length - k.length).abs() > 2) continue;
    final d = _editDistance(low, k);
    final limit = k.length >= 8 ? 2 : 1;
    if (d <= limit && d < bestD) {
      best = k;
      bestD = d;
    } else if (d == bestD && d <= limit) {
      best = null; // двозначно
    }
  }
  if (best == null) return line;
  final fixed = word == word.toUpperCase() ? best.toUpperCase() : best[0].toUpperCase() + best.substring(1);
  return line.replaceRange(m.start + m.group(1)!.length, m.end, fixed);
}

/// Розбір чека з перевіркою за підсумком. Чек сам задає рівність «сума позицій =
/// СУМА»; якщо вона не виконується, пробуємо типові OCR-виправлення («150»
/// замість «1.50», зниклий «*» у розмірі «35*26*51»), а якщо суми все ще не
/// вистачає, додаємо рядок «Не розпізнано» на різницю, щоб користувач поправив
/// його, а не втратив гроші. [fillMissing] = false - такого рядка не додаємо
/// (у «Фінансах» різницю в будь-який бік показує рядок «Корегування»).
List<ReceiptRow> parseReceipt(String text, {bool fillMissing = true}) {
  text = _unwrap(text);
  final rows = _parseOnce(text);
  final declared = _declaredTotal(text, _rowsSum(rows));
  if (declared == null || declared < 1 || _sumMatches(_rowsSum(rows), declared, text)) return rows;
  for (final v in _ocrVariants(text)) {
    final r = _parseOnce(v);
    if (r.isNotEmpty && _sumMatches(_rowsSum(r), declared, v)) return r;
  }
  final missing = _to(declared - _rowsSum(rows), 2);
  if (fillMissing && missing >= 0.5 && declared < 100000) {
    return [
      ...rows,
      ReceiptRow(name: rows.isEmpty ? 'Покупка (без розбивки)' : 'Не розпізнано', price: missing),
    ];
  }
  return rows;
}

/// Чек підтверджує сам себе: сума прочитаних позицій дорівнює сумі, надрукованій на
/// чеку. Перевірка сувора - без жодної підгонки: ціну позиції не можна вивести з
/// підсумку, а підсумок - із суми позицій (інакше рівність виконується завжди).
bool receiptSelfVerified(String text) {
  text = _unwrap(text);
  if (_novaPoshtaTotal(text) != null) return false; // одна позиція на всю суму - звіряти нема з чим
  final rows = _parseOnce(text, fill: false);
  if (rows.isEmpty || rows.any((r) => r.price <= 0)) return false;
  final declared = _declaredTotal(text);
  if (declared == null || declared < 1) return false;
  return (_rowsSum(rows) - declared).abs() <= 0.02;
}

/// Той самий чек, прочитаний кількома способами ([variants]: перший - основний).
/// Береться основний текст; інший - лише коли він підтверджує сам себе
/// ([receiptSelfVerified]), а основний - ні. Тож заміна можлива тільки на варіант,
/// правильність якого засвідчує сам чек.
String pickReceiptText(List<String> variants) {
  if (variants.isEmpty) return '';
  if (variants.length < 2 || receiptSelfVerified(variants.first)) return variants.first;
  for (final v in variants.skip(1)) {
    if (receiptSelfVerified(v)) return v;
  }
  return variants.first;
}

/// Суми, розірвані переносом рядка («449» + «.00 Д»), - знову одним числом.
String _unwrap(String t) => joinWrappedSumLines(t.split('\n')).join('\n');

double _rowsSum(List<ReceiptRow> rows) => _to(rows.fold<double>(0, (a, r) => a + r.total), 2);

/// Сума позицій збігається з підсумком (чек із «ЗАОКРУГЛЕННЯМ» - з точністю до 0.5).
bool _sumMatches(double sum, double declared, String text) {
  final d = (sum - declared).abs();
  return d <= 0.02 || (d <= 0.5 && RegExp(r'[зс][а-яіїє]?[ао]кру', caseSensitive: false).hasMatch(text));
}

/// Варіанти тексту з виправленими типовими помилками OCR.
Iterable<String> _ocrVariants(String text) sync* {
  // «Київхліб 150 Н» → «1.50 Н»: загублена крапка в ціні в кінці рядка
  final dot = text
      .split('\n')
      .map((l) => RegExp(r'\d[.,]\d{2}(?!\d)').hasMatch(l)
          ? l
          : l.replaceFirstMapped(RegExp(r'(?<=\s)(\d{1,3})(\d{2})(?=\s*[A-Za-zА-ЯІЇЄҐ]?\s*$)'), (m) => '${m[1]}.${m[2]}'))
      .join('\n');
  // «35*2651», «3526*51» → «35*26*51»: загублена зірочка в розмірі
  String star(String t) => t.replaceAllMapped(RegExp(r'\b(\d{2})(\*?)(\d{2})(\*?)(\d{2})\b'), (m) {
        final a = m[2]!.isNotEmpty, b = m[4]!.isNotEmpty;
        return a != b ? '${m[1]}*${m[3]}*${m[5]}' : m[0]!;
      });
  yield dot;
  yield star(text);
  yield star(dot);
}

/// Підсумок, надрукований на чеку («СУМА 1 250,00», «РАЗОМ: 97.00»; число може
/// стояти й у наступному рядку). null - не знайдено. Потрібен, щоб звірити
/// суму розпізнаної таблиці з чеком.
double? receiptDeclaredTotal(String text) {
  text = _unwrap(text);
  final np = _novaPoshtaTotal(text);
  if (np != null) return np;
  final rows = parseReceipt(text);
  final sum = rows.isEmpty ? null : _to(rows.fold<double>(0, (a, r) => a + r.total), 2);
  return _declaredTotal(text, sum);
}

/// Чек Нової пошти (переказ коштів, НоваПей): це оплата доставки, одна позиція
/// на всю суму. null - чек не від Нової пошти або суму не знайдено.
double? _novaPoshtaTotal(String text) {
  if (!RegExp(r'нова\s*пошта|новапей|novapay', caseSensitive: false).hasMatch(text)) return null;
  final money = RegExp(r'(\d[\d ]*[.,]\d{1,2})(?!\d)');
  double? lastIn(RegExp key) {
    double? res;
    final votes = <double, int>{};
    for (final raw in text.split('\n')) {
      final l = _fixDigits(raw.trim());
      if (!key.hasMatch(l)) continue;
      final all = money.allMatches(l).toList();
      if (all.isEmpty) continue;
      final v = double.tryParse(all.last.group(1)!.replaceAll(' ', '').replaceAll(',', '.'));
      if (v != null && v > 0) {
        res = v;
        votes[v] = (votes[v] ?? 0) + 1;
      }
    }
    return res;
  }

  // кілька переказів в одному чеку: підсумок - останній «Загальна сума»
  return lastIn(RegExp(r'до сплати', caseSensitive: false)) ??
      lastIn(RegExp(r'загальна сума', caseSensitive: false)) ??
      lastIn(RegExp(r'засіб оплати', caseSensitive: false));
}

double? _declaredTotal(String text, [double? rowsSum]) {
  final lines = [
    for (final l in text.split('\n'))
      if (l.trim().isNotEmpty) _fixKeywords(_fixDigits(l.trim()))
  ];
  final money = RegExp(r'(\d[\d ]*[.,]\d{2})(?!\d)');
  double? read(String l) {
    final all = money.allMatches(l).toList();
    if (all.isEmpty) return null;
    double? val(RegExpMatch m) => double.tryParse(m.group(1)!.replaceAll(' ', '').replaceAll(',', '.'));
    final last = val(all.last);
    // «СУМА ПДВ А = 20.00% 43,87 7.31 0,13»: останнє число - залишок заокруглення,
    // сума - перше число, що не є відсотком
    if (last != null && last < 1 && all.length >= 2) {
      for (final m in all) {
        if (RegExp(r'^\s*%').hasMatch(l.substring(m.end))) continue;
        final v = val(m);
        if (v != null && v >= 1) return v;
      }
    }
    return last;
  }

  // та сама сума друкується кілька разів («СУМА», «ДО СПЛАТИ», «БЕЗГОТІВКОВА»,
  // «КАРТКА»): OCR псує зазвичай один рядок, тож перемагає значення, що
  // повторилось
  final votes = <double, int>{};
  final pay = RegExp(r'^(до сплат|безго|картка)', caseSensitive: false);
  for (final l in lines) {
    final low = l.toLowerCase();
    if (!pay.hasMatch(low) && !RegExp(r'^[сc][уy][мm][аa](?![а-яіїєґa-z])').hasMatch(low)) continue;
    final v = read(l);
    if (v != null) votes[v] = (votes[v] ?? 0) + 1;
  }
  double? best;
  votes.forEach((v, n) {
    if (n >= 2 && (best == null || n > votes[best]!)) best = v;
  });
  if (best != null) return best;

  // непряма перевірка: сума розпізнаних позицій надрукована серед підсумкових
  // рядків (СУМА, ДО СПЛАТИ, БЕЗГОТІВКОВА...) - отже, позиції прочитано вірно
  if (rowsSum != null && rowsSum >= 1) {
    for (final l in lines) {
      if (!RegExp(r'сума|сплат|безго|картк|готівк', caseSensitive: false).hasMatch(l)) continue;
      for (final m in money.allMatches(l)) {
        final v = double.tryParse(m.group(1)!.replaceAll(' ', '').replaceAll(',', '.'));
        if (v != null && (v - rowsSum).abs() < 0.005) return rowsSum;
      }
    }
  }
  if (rowsSum != null && votes.containsKey(rowsSum)) return rowsSum;
  for (var i = 0; i < lines.length; i++) {
    final low = lines[i].toLowerCase();
    if (!_end.hasMatch(low)) continue;
    // рядок лише з ПДВ - це податок, а не підсумок
    if (low.contains('пдв') && !RegExp(r'^(сума|до сплат)').hasMatch(low)) continue;
    final v = read(lines[i]) ?? (i + 1 < lines.length ? read(lines[i + 1]) : null);
    if (v != null) return v;
  }
  // «СУМА» не прочиталась - беремо найчастіше значення з рядків оплати
  if (rowsSum != null && votes.containsKey(rowsSum)) return rowsSum;
  double? any;
  votes.forEach((v, n) {
    if (any == null || n > votes[any]!) any = v;
  });
  if (any != null) return any;
  // готівка мінус решта
  double? cash, change;
  for (final l in lines) {
    final low = l.toLowerCase();
    if (low.startsWith('готівка')) cash = read(l);
    if (low.startsWith('решта')) change = read(l);
  }
  if (cash != null && change != null && cash > change) return _to(cash - change, 2);
  return null;
}
