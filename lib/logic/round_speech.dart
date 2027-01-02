import '../data/models.dart';
import '../l10n/l10n.dart';
import '../ui/icons.dart' show kQueenAbsent, kQueenMarkKey, queenColorShown, queenTagChoices;
import 'spoken_numbers.dart';

/// Обхід голосом: що сказано біля вулика -> що записати. Модель голосу українська, тож і слова тут українські.
///
/// «Матка є, сім вуличок, медові рамки чотири, зберегти» -> матка, вулички, свій показник і команда. Порядок
/// слів вільний, число - перед назвою чи після неї.
enum RoundCommand {
  /// «зберегти»
  save,

  /// «без змін» - лише дата огляду
  noChange,

  /// «спочатку» - стерти сказане
  clear,

  /// «пропустити» - до камери, нічого не записавши
  skip,

  /// «закінчити обхід»
  finish,

  /// «виправити» - повернутись до щойно записаного вулика
  fix,
}

/// Розібране сказане.
class RoundSaid {
  /// id показника -> значення, як воно зберігається.
  final Map<String, String> values;

  /// Те саме людськими словами, по рядку на показник: показати й прочитати вголос.
  final List<String> lines;
  final String? note;
  final RoundCommand? command;

  /// Слова, з яких нічого не вийшло («не розчув»).
  final String rest;
  const RoundSaid(
      {this.values = const {}, this.lines = const [], this.note, this.command, this.rest = ''});

  bool get isEmpty => values.isEmpty && note == null;
}

/// Слова тексту: малі літери, однакові апострофи, без розділових знаків.
List<String> spokenWords(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[’ʼ`´]'), "'")
    .replaceAll(RegExp(r"[^0-9a-zа-яіїєґ' ]"), ' ')
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .toList();

const _save = {'зберегти', 'збережи', 'зберігай', 'зберігати', 'записати', 'запиши', 'записуй'};
const _clear = {'спочатку', 'скасувати', 'скасуй', 'стерти', 'зітри'};
const _skip = {'пропустити', 'пропусти', 'пропускаю'};
const _finish = {'закінчити', 'закінчуй', 'закінчив', 'завершити', 'досить'};
const _fix = {'виправити', 'виправ', 'виправляй'};
const _fillers = {
  'і', 'й', 'та', 'а', 'є', 'так', 'там', 'тут', 'ну', 'от', 'ось', 'все', 'всього', 'добре', 'вулик', 'бджіл',
  'бджолами', 'штук', 'штуки', 'обхід', 'далі', 'будь', 'ласка', 'на', 'місці', 'в', 'у', 'з', 'її', 'його',
};

bool _isNo(String w) => w == 'немає' || w == 'нема' || w == 'нету' || w == 'відсутня' || w == 'відсутні';

/// Число в словах: де воно і яке.
class _Num {
  final int from, to; // [from, to)
  final String value; // «7», «2,5»
  const _Num(this.from, this.to, this.value);
}

/// Усі числа в [w]. «сім чотири» - два числа, «двадцять п'ять» - одне.
List<_Num> _numbers(List<String> w) {
  final out = <_Num>[];
  var i = 0;
  while (i < w.length) {
    if (spokenToNumber(w[i], decimal: false) == null && w[i] != 'півтора' && w[i] != 'півтори') {
      i++;
      continue;
    }
    var j = i + 1;
    var last = _rank(w[i]);
    while (j < w.length) {
      final r = _rank(w[j]);
      // наступне слово числа менше за попереднє: «сто двадцять п'ять»; «тисяча» множить
      if (r == null || last == null || r >= last) break;
      if (last == 2 && (int.tryParse(spokenToNumber(w[j - 1], decimal: false) ?? '') ?? 0) < 20) break; // 10-19
      last = r;
      j++;
    }
    var value = spokenToNumber(w.sublist(i, j).join(' ')) ?? '';
    if (j + 1 < w.length && w[j] == 'з' && w[j + 1].startsWith('половин')) {
      value = spokenToNumber(w.sublist(i, j + 2).join(' ')) ?? value;
      j += 2;
    } else if (j + 1 < w.length && (w[j] == 'кома' || w[j] == 'крапка')) {
      final d = spokenToNumber(w.sublist(i, j + 2).join(' '));
      if (d != null) {
        value = d;
        j += 2;
      }
    }
    if (value.isNotEmpty) out.add(_Num(i, j, value));
    i = j;
  }
  return out;
}

/// Розряд слова-числа: сотні 3, десятки й 10-19 - 2, одиниці 1; не число - null.
int? _rank(String w) {
  final n = int.tryParse(spokenToNumber(w, decimal: false) ?? '');
  if (n == null) return null;
  return n >= 100 ? 3 : n >= 10 ? 2 : 1;
}

/// Корінь слова назви, щоб «рамки», «рамок», «рамка» збігались: без закінчення.
String _stem(String w) {
  final n = w.length <= 4 ? w.length - 1 : w.length - 2;
  return w.substring(0, n.clamp(1, 7));
}

/// «рамк» / «рамок»: вставний голосний перед останнім приголосним кореня.
bool _sameWord(String said, String stem) {
  if (said.startsWith(stem)) return true;
  if (stem.length < 3) return false;
  final a = stem.substring(0, stem.length - 1), b = stem.substring(stem.length - 1);
  return said.startsWith('$aо$b') || said.startsWith('$aе$b');
}

class _Hit {
  final Parameter p;
  final int from, to;
  const _Hit(this.p, this.from, this.to);
}

/// Розібрати [text]: [params] - показники цього вулика, [latest] - останні їхні значення.
RoundSaid parseRound(String text, List<Parameter> params, {Map<String, String?> latest = const {}}) {
  var w = spokenWords(text);
  RoundCommand? cmd;
  // --- команди
  for (var i = 0; i + 1 < w.length; i++) {
    final a = w[i], b = w[i + 1];
    if ((a == 'без' && b.startsWith('змін')) ||
        (a.startsWith('змін') && _isNo(b)) ||
        (_isNo(a) && b.startsWith('змін')) ||
        (a == 'не' && b.startsWith('змінил'))) {
      cmd = RoundCommand.noChange;
      w = [...w.sublist(0, i), ...w.sublist(i + 2)]..remove('нічого');
      break;
    }
  }
  if (cmd == null && w.contains('беззмін')) {
    cmd = RoundCommand.noChange;
    w = [for (final x in w) if (x != 'беззмін') x];
  }
  for (final (set, c) in const [
    (_save, RoundCommand.save),
    (_finish, RoundCommand.finish),
    (_skip, RoundCommand.skip),
    (_fix, RoundCommand.fix),
    (_clear, RoundCommand.clear),
  ]) {
    if (!w.any(set.contains)) continue;
    cmd ??= c;
    // «стерти»: усе до команди стерто, після неї говорять наново
    w = c == RoundCommand.clear
        ? w.sublist(w.lastIndexWhere(set.contains) + 1)
        : [for (final x in w) if (!set.contains(x)) x];
  }

  // --- нотатка: усе після слова «нотатка»
  String? note;
  final ni = w.indexWhere((x) => x.startsWith('нотатк') || x.startsWith('примітк'));
  if (ni >= 0) {
    final t = w.sublist(ni + 1).join(' ').trim();
    if (t.isNotEmpty) note = t[0].toUpperCase() + t.substring(1);
    w = w.sublist(0, ni);
  }

  final used = List.filled(w.length, false);
  final values = <String, String>{};
  final lines = <String, String>{}; // id -> рядок (повторили - останнє)
  void put(Parameter p, String v, String line) {
    values[p.id] = v;
    lines
      ..remove(p.id)
      ..[p.id] = line;
  }

  void use(int a, int b) {
    for (var i = a; i < b; i++) {
      if (i >= 0 && i < used.length) used[i] = true;
    }
  }

  // --- матка
  final queen = params.where((p) => p.baseKey == kQueenMarkKey).firstOrNull;
  if (queen != null) {
    for (var i = 0; i < w.length; i++) {
      if (!(w[i].startsWith('матк') || w[i].startsWith('маток') || w[i].startsWith('матц'))) continue;
      final before = i > 0 ? w[i - 1] : '', after = [for (var k = i + 1; k < w.length && k <= i + 3; k++) w[k]];
      if (_isNo(before) || before == 'без' || (after.isNotEmpty && _isNo(after.first))) {
        put(queen, kQueenAbsent, tr.queenAbsent);
        use(_isNo(before) || before == 'без' ? i - 1 : i, i + 1 + (after.isNotEmpty && _isNo(after.first) ? 1 : 0));
        continue;
      }
      String? mark;
      var end = i + 1;
      final unmarked = after.length >= 2 && (after[0] == 'без' || after[0] == 'не') &&
          (after[1].startsWith('мітк') || after[1].startsWith('міч') || after[1].startsWith('кольор'));
      if (unmarked) {
        mark = queenTagChoices.first.$1;
        end = i + 3;
      } else {
        for (final (label, color) in queenTagChoices) {
          if (color == null) continue;
          final stem = label.toLowerCase().substring(0, 3);
          if (before.startsWith(stem)) {
            mark = label;
            use(i - 1, i);
          }
          for (var k = 0; k < after.length; k++) {
            if (!after[k].startsWith(stem)) continue;
            mark = label;
            end = i + 2 + k;
          }
        }
      }
      // колір не назвали - лишається той, що був; матки не було - «без кольору»
      final was = latest[queen.id];
      final keep = queenTagChoices.any((c) => c.$1 == was) ? was! : queenTagChoices.first.$1;
      final v = mark ?? keep;
      put(queen, v,
          mark == null || mark == queenTagChoices.first.$1 ? tr.roundQueenHere : tr.roundQueenColor(queenColorShown(v)));
      use(i, end);
    }
  }

  // --- числа, «так / ні» й списки за назвою показника
  final nums = _numbers(w);
  final taken = <_Num>{};
  final frames = params.where((p) => p.baseKey == 'bee_frames').firstOrNull;
  final hits = <_Hit>[];
  for (final p in params) {
    if (p.baseKey != null) continue;
    final stems = [for (final x in spokenWords(p.name)) if (x.length > 2) _stem(x)];
    if (stems.isEmpty) continue;
    for (var i = 0; i < w.length; i++) {
      var k = i, n = 0;
      while (k < w.length && n < stems.length && _sameWord(w[k], stems[n])) {
        k++;
        n++;
      }
      if (n == stems.length) hits.add(_Hit(p, i, k));
    }
  }
  if (frames != null) {
    for (var i = 0; i < w.length; i++) {
      if (used[i]) continue;
      final own = hits.any((h) => i >= h.from && i < h.to);
      // «вуличок», а хто рахує силу рамками - «сім рамок»
      if (w[i].startsWith('вулич') || w[i].startsWith('улич') || (!own && (w[i].startsWith('рамк') || w[i] == 'рамок'))) {
        hits.add(_Hit(frames, i, i + 1));
      }
    }
  }
  // довша назва - точніша: «медові рамки» раніше за «рамки»
  hits.sort((a, b) => (b.to - b.from) != (a.to - a.from) ? (b.to - b.from) - (a.to - a.from) : a.from - b.from);
  final free = <_Hit>[];
  for (final h in hits) {
    if (free.any((x) => h.from < x.to && x.from < h.to)) continue;
    free.add(h);
  }
  free.sort((a, b) => a.from - b.from);
  for (final h in free) {
    final p = h.p;
    switch (p.dataType) {
      case DataTypes.int_ || DataTypes.float_:
        final n = nums.where((n) => !taken.contains(n) && n.to == h.from).firstOrNull ??
            nums.where((n) => !taken.contains(n) && n.from >= h.to && n.from <= h.to + 1 &&
                (n.from == h.to || _fillers.contains(w[h.to]))).firstOrNull;
        var v = n?.value;
        if (v == null && ((h.from > 0 && _isNo(w[h.from - 1])) || (h.to < w.length && _isNo(w[h.to])))) v = '0';
        if (v == null || (p.dataType == DataTypes.int_ && v.contains(','))) continue;
        if (n != null) {
          taken.add(n);
          use(n.from, n.to);
        }
        use(h.from, h.to);
        put(p, v, p == frames ? tr.roundFrames(int.parse(v)) : '${p.name}: $v${p.unit == null ? '' : ' ${p.unit}'}');
      case DataTypes.bool_:
        final no = (h.from > 0 && _isNo(w[h.from - 1])) || (h.to < w.length && (_isNo(w[h.to]) || w[h.to] == 'ні'));
        put(p, no ? DataTypes.no : DataTypes.yes, '${p.name}: ${no ? tr.answerNo.toLowerCase() : tr.roundYes}');
        use(h.from - (h.from > 0 && _isNo(w[h.from - 1]) ? 1 : 0), h.to + 1);
      case DataTypes.choice:
        for (final o in p.options) {
          final stems = [for (final x in spokenWords(o)) _stem(x)];
          final at = [for (var i = h.to; i < w.length && i <= h.to + 3; i++) i]
              .where((i) => stems.isNotEmpty && i + stems.length <= w.length &&
                  [for (var k = 0; k < stems.length; k++) _sameWord(w[i + k], stems[k])].every((x) => x))
              .firstOrNull;
          if (at == null) continue;
          put(p, o, '${p.name}: $o');
          use(h.from, at + stems.length);
          break;
        }
      default:
        break; // текст, дата й колір - рукою
    }
  }

  final rest = [for (var i = 0; i < w.length; i++) if (!used[i] && !_fillers.contains(w[i])) w[i]].join(' ');
  return RoundSaid(
    values: values,
    lines: [...lines.values, if (note != null) tr.roundNote(note)],
    note: note,
    command: cmd,
    rest: rest,
  );
}

/// «Дванадцять», «вулик дванадцять», «номер дванадцять»: номери вуликів [names] (по порядку), яким сказане
/// підходить. Порожньо - сказано не номер або такого вулика немає ([saidHiveNumber] каже, який назвали).
List<int> matchHive(String text, List<String> names) {
  final w = spokenWords(text);
  final n = saidHiveNumber(text);
  final said = w.join(' ');
  final exact = [
    for (var i = 0; i < names.length; i++)
      if (said.isNotEmpty && spokenWords(names[i]).join(' ') == said) i
  ];
  if (exact.isNotEmpty || n == null) return exact;
  final same = [
    for (var i = 0; i < names.length; i++)
      if (_numberOf(names[i]) == n) i
  ];
  if (same.length < 2) return same;
  // «Вулик 12» і «Лежак 12»: за словом; самий номер - звичайний вулик
  final word = w.where((x) => x != 'номер' && x != 'вулик' && spokenToNumber(x, decimal: false) == null).firstOrNull ?? 'вулик';
  final byWord = [for (final i in same) if (spokenWords(names[i]).any((x) => _sameWord(x, _stem(word)))) i];
  return byWord.isEmpty ? same : byWord;
}

/// Номер у назві вулика: останній («Вулик 12», «Ряд 2×3 4» - це 4).
int? _numberOf(String name) => RegExp(r'\d+').allMatches(name).map((m) => int.parse(m[0]!)).lastOrNull;

/// Номер вулика, якщо сказано саме номер: «дванадцять», «вулик дванадцять». Довша розмова поруч - не номер.
int? saidHiveNumber(String text) {
  final w = [for (final x in spokenWords(text)) if (!_fillers.contains(x) || x == 'вулик') x];
  final nums = _numbers(w);
  if (nums.length != 1) return null;
  final other = w.length - (nums.single.to - nums.single.from) - (w.contains('вулик') && w.contains('номер') ? 1 : 0);
  return other > 1 ? null : int.tryParse(nums.single.value);
}
