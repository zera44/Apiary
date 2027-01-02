import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../logic/receipt_pick.dart';
import '../logic/stock_format.dart';
import '../services/receipt_ocr.dart';
import 'qr_scan_screen.dart';
import 'receipt_markup_screen.dart';
import '../logic/spoken_money.dart';
import '../ui/say_sheet.dart';
import '../ui/common.dart';
import '../ui/date_picker.dart';
import '../ui/fin_date_row.dart';
import '../ui/fin_style.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'fin_category_screen.dart';
import 'fin_pick_category_screen.dart';
import '../ui/thousands_input.dart';
import '../l10n/l10n.dart';
import '../tutorial/fin_lesson.dart';
import '../tutorial/guided.dart';

/// Нова витрата / дохід. Одна таблиця «Товар / К-сть / Ціна» і для ручного
/// введення, і для розпізнаного чека; категорія - з довідника; рядки з «на
/// склад» стають приходом на складі. Сума за замовчуванням рахується з
/// таблиці, але її можна виправити (знижка, округлення).
class FinAddScreen extends StatefulWidget {
  final Repository repo;
  final String kind;

  /// Фото чека: одразу відкривається режим «З чека» і чек розпізнається.
  final String? imagePath;

  /// Чим розпізнавати (у тестах підміняється).
  final ReceiptOcr? ocr;

  /// Зміна наявного запису: той самий екран, заповнений тим, що обрано раніше.
  final FinEntry? edit;

  /// Урок: сюди пишеться введене, щоб «Назад» після запису знову відкрив заповнену форму.
  final FinDraft? draft;
  const FinAddScreen(
      {super.key,
      required this.repo,
      this.kind = kFinExpense,
      this.imagePath,
      this.ocr,
      this.edit,
      this.draft});

  @override
  State<FinAddScreen> createState() => _FinAddScreenState();
}

/// Введене в «Новій операції» (для «Назад» в уроці).
class FinDraft {
  String? kind, categoryId, accountId;
  String sum = '', note = '';
  DateTime? date;
}

class _FLine {
  bool toStock;

  /// Користувач сам торкнувся позначки «на склад» - категорія її більше не змінює.
  bool touched = false;
  final TextEditingController name;
  final TextEditingController qty;
  final TextEditingController price;
  final FocusNode focus = FocusNode();
  String unit;

  /// «Корегування»: різниця між сумою чека і сумою позицій, рахується сама.
  /// Ціна може бути від'ємною (позицій прочитано на більшу суму, ніж на чеку).
  final bool adjust;

  /// Рядок прочитано з чека: чек перезняли - замінюється новим (вписані самим лишаються).
  final bool scanned;

  _FLine(
      {String name = '',
      double qty = 1,
      String unit = 'шт',
      double price = 0,
      this.toStock = false,
      this.adjust = false,
      this.scanned = false})
      : name = TextEditingController(text: name),
        qty = TextEditingController(text: formatAmount(qty)),
        price = TextEditingController(text: price == 0 ? '' : formatMoney(price)),
        unit = unit;

  double? get qtyValue => parseAmount(qty.text);
  double? get priceValue {
    final t = price.text.trim();
    if (adjust && t.startsWith('-')) {
      final v = parseAmount(t.substring(1));
      return v == null ? null : -v;
    }
    return parseAmount(t);
  }

  /// Порожній рядок (нічого не введено) - ігнорується.
  bool get empty => name.text.trim().isEmpty && price.text.trim().isEmpty;

  bool get valid =>
      name.text.trim().isNotEmpty &&
      (qtyValue ?? 0) > 0 &&
      priceValue != null &&
      amountFitsUnit(qtyValue!, unit);

  double get total => valid ? qtyValue! * priceValue! : 0;

  void dispose() {
    name.dispose();
    qty.dispose();
    price.dispose();
    focus.dispose();
  }
}

class _FinAddScreenState extends State<FinAddScreen> {
  late String _kind = widget.edit?.kind ?? widget.draft?.kind ?? widget.kind;
  final _note = TextEditingController();
  bool _accountFromOp = false;
  List<FinCategory> _cats = [];
  String? _catId;
  List<FinAccount> _accounts = [];
  String? _accountId;
  Map<String, double> _rates = const {kFinUah: 1};
  Map<String, double> _balances = {};
  final _accAmt = TextEditingController();
  final List<_FLine> _lines = [];
  final _sum = TextEditingController();
  bool _sumManual = false;
  DateTime _date = DateTime.now();
  bool _saving = false;

  // склад: підказки назв і останні ціни
  List<StockItem> _stock = [];
  Map<String, double> _prices = {};

  // чек
  /// Чек розпізнається: замість суми - кружечок, суму й товари не вписати, «Додати» не натискається.
  /// Відкрили одразу з фото - так із першого кадру.
  late bool _reading = widget.imagePath != null;

  /// Довше не чекаємо: розпізнавання зависло - далі як «не вдалося», форма не лишається заблокованою.
  static const _scanLimit = Duration(seconds: 90);

  /// Чек прочитати не вдалося - підказка під порожньою сумою, доки її не впишуть.
  bool _scanFailed = false;
  String? _receiptNote;
  bool _receiptOk = false;

  /// Сума позицій не зійшлась із чеком: жовте попередження, різниця - у «Корегуванні».
  bool _receiptSoft = false;

  /// Рядок «Корегування» перераховується сам, доки людина не виправила його вручну.
  bool _autoAdjust = false;

  /// Скільки позицій прочитано з чека (для примітки).
  int _receiptRows = 0;
  double? _declared;
  bool _hasReceipt = false;

  /// Таблицю товарів розкрито кнопкою біля коментаря (розпізнаний чек відкриває її сам).
  bool _showTable = false;

  /// Розмічений чек (для перегляду розмітки на фото).
  MarkedReceipt? _marked;

  /// Чому розмітка не вийшла (показується в примітці).
  String? _markFail;

  /// Пропущені кроки дочитування (розмітка відпрацювала без них).
  String? _markSkip;

  Repository get repo => widget.repo;
  bool get _editing => widget.edit != null;

  /// Рядки таблиці прив'язані до складу: у зміні вони лише для перегляду, сума - з них.
  bool get _locked => _editing && widget.edit!.lineCount > 0;
  ReceiptOcr get _ocr => widget.ocr ?? ReceiptOcr.instance;
  bool get _expense => _kind == kFinExpense;

  FinAccount? get _account {
    for (final a in _accounts) {
      if (a.id == _accountId) return a;
    }
    return null;
  }

  /// Суму у валюті рахунку вписали самі - за курсом більше не перераховується.
  bool _accManual = false;

  /// Сума у валюті рахунку - за курсом НБУ із суми в гривнях, поки її не вписали самі.
  void _autoAcc() {
    final a = _account;
    if (a == null || !a.foreign || _accManual) return;
    final x = parseAmount(_sum.text), r = _rates[a.currency];
    _accAmt.text = x == null || !(x > 0) || r == null ? '' : formatMoney(x / r);
  }

  /// Рахунок в іншій валюті: сума в ній + еквівалент у гривнях (для статистики).
  Widget _foreignAmount() {
    final a = _account;
    if (a == null || !a.foreign) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: TextField(
        key: const ValueKey('fin-account-amount'),
        controller: _accAmt,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: thousandsInput,
        style: TextStyle(color: AppColors.text, fontSize: 20),
        decoration: InputDecoration(
          labelText: tr.finAccountAmount(a.currency),
          suffixText: currencySymbol(a.currency),
        ),
        onChanged: (v) {
          _accManual = v.trim().isNotEmpty;
          final x = parseAmount(v), r = _rates[a.currency];
          // сума з рядків таблиці не змінюється
          if (x != null && r != null && !_locked) {
            setState(() {
              _sum.text = formatMoney(x * r);
              _sumManual = true;
            });
          }
        },
      ),
    );
  }

  FinCategory? get _cat {
    for (final c in _cats) {
      if (c.id == _catId) return c;
    }
    return null;
  }

  /// Урок «Фінанси»: сума - лише з репліки (спершу дохід, потім витрата), інакше підсумок не зійшовся б.
  bool _inLesson = false, _sumWrong = false;
  double get _lessonSum => FinLesson.expense;
  bool get _sumDone => parseAmount(_sum.text) == _lessonSum;

  void _sumTyped(String v) {
    setState(() {
      _sumManual = true;
      _scanFailed = false;
      _autoAcc();
      _sumWrong = _inLesson && !FinLesson.begins(v.replaceAll(RegExp(r'\s'), ''), formatAmount(_lessonSum));
    });
    if (_inLesson && _sumDone) FocusScope.of(context).unfocus(); // далі - рахунок
  }

  /// «Назад» у формі: скасовується лише останнє - категорія, рахунок (список знову відкрито), сума, «Дохід».
  Future<bool> _lessonBack(String key) async {
    if (!mounted) return false;
    switch (key) {
      case 'fin-op-cat':
        setState(() => _catId = null);
      case 'fin-acc-pick':
        setState(() => _accountId = null);
        unawaited(_pickAccount());
        return true;
      case 'free:fin-sum':
        setState(() {
          _sum.clear();
          _sumWrong = false;
        });
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
    final e = widget.edit;
    if (e != null) {
      _catId = e.categoryId;
      _date = e.date;
      _note.text = e.comment ?? '';
      _sum.text = formatMoney(e.amount);
      _sumManual = true;
      if (e.accountAmount != null) {
        _accAmt.text = formatMoney(e.accountAmount!);
        _accManual = true;
      }
      for (final l in e.lines) {
        _lines.add(_FLine(name: l.name, qty: l.qty, unit: l.unit, price: l.price, toStock: l.toStock));
      }
    }
    final d = widget.draft;
    if (d != null && d.kind != null) {
      _catId = d.categoryId;
      _accountId = d.accountId;
      _date = d.date ?? _date;
      _note.text = d.note;
      _sum.text = d.sum;
      _sumManual = d.sum.isNotEmpty;
    }
    if (_lines.isEmpty) _lines.add(_FLine());
    _load().then((_) {
      if (widget.imagePath != null) _recognize(widget.imagePath!);
    });
  }

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    widget.draft
      ?..kind = _kind
      ..categoryId = _catId
      ..accountId = _accountId
      ..date = _date
      ..note = _note.text
      ..sum = _sum.text;
    for (final l in _lines) {
      l.dispose();
    }
    _noField.dispose();
    _sum.dispose();
    _note.dispose();
    _accAmt.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // спершу головне - категорії й рахунки: збій чи затримка решти (склад, курси,
    // залишки) не повинні лишати екран без категорій
    final cats = await repo.listFinCategories(kind: _kind);
    final accounts = await repo.listFinAccounts();
    Future<T> safe<T>(Future<T> Function() f, T fallback) async {
      try {
        return await f();
      } catch (e, st) {
        debugPrint('fin_add _load: $e\n$st');
        return fallback;
      }
    }

    final opAccount = _editing && !_accountFromOp
        ? await safe(() => repo.finOpAccountId(widget.edit!.id), null)
        : null;
    if (!mounted) return;
    setState(() {
      _accounts = accounts;
      if (opAccount != null && accounts.any((a) => a.id == opAccount)) {
        _accountId = opAccount;
        _accountFromOp = true;
      }
      // новий запис: рахунок і категорію людина ставить сама щоразу (без
      // минулого вибору); єдиний рахунок - обирати нема з чого, він і стоїть
      if (_accountId != null && !accounts.any((a) => a.id == _accountId)) _accountId = null;
      if (_accountId == null && accounts.length == 1) _accountId = accounts.first.id;
      _cats = cats;
      if (_catId != null && !cats.any((c) => c.id == _catId)) _catId = null;
    });
    final stock = await safe(() => repo.listStockItems(), <StockItem>[]);
    final prices = await safe(() => repo.lastStockPrices(), <String, double>{});
    final rates = await safe(() => repo.finRates(), <String, double>{kFinUah: 1});
    final balances = await safe(() => repo.finAccountBalances(), <String, double>{});
    if (!mounted) return;
    setState(() {
      _rates = rates;
      _balances = balances;
      _stock = stock;
      _prices = prices;
      _autoAcc();
    });
  }


  // ------------------------------------------------------------- розрахунки

  double get _tableSum => [for (final l in _lines) if (!l.empty) l.total].fold(0.0, (a, b) => a + b);

  void _syncSum() {
    _updateAdjust();
    if (_sumManual) return;
    final t = _tableSum;
    _sum.text = t > 0 ? formatMoney(t) : '';
    _autoAcc();
  }

  void _changed() {
    setState(_syncSum);
  }

  /// Звірка з чеком: сума позицій (без «Корегування») проти суми чека.
  /// Зійшлась - рядка «Корегування» немає; ні - він дорівнює різниці.
  void _updateAdjust() {
    final d = _declared;
    if (!_autoAdjust || d == null) return;
    final items = [for (final l in _lines) if (!l.empty && !l.adjust) l.total].fold(0.0, (a, b) => a + b);
    final diff = ((d - items) * 100).round() / 100;
    final word = tr.receiptRows(_receiptRows);
    _FLine? adj;
    for (final l in _lines) {
      if (l.adjust) adj = l;
    }
    if (diff.abs() < 0.015) {
      if (adj != null) {
        _lines.remove(adj);
        adj.dispose();
      }
      _receiptOk = true;
      _receiptSoft = false;
      _receiptNote = tr.receiptOk(word);
      return;
    }
    if (adj == null) {
      adj = _FLine(name: tr.receiptAdjustName, qty: 1, unit: 'шт', adjust: true)..touched = true;
      _lines.add(adj);
    }
    final text = diff < 0 ? '-${formatMoney(-diff)}' : formatMoney(diff);
    if (adj.price.text != text) adj.price.text = text;
    _receiptOk = false;
    _receiptSoft = true;
    _receiptNote = _receiptRows == 0
        ? tr.receiptTotalOnly(uah(d))
        : tr.receiptAdjust(word, uah(items), uah(d), '${diff < 0 ? '−' : '+'}${uah(diff)}');
  }

  /// Людина сама змінила «Корегування»: далі воно не перераховується, а
  /// розбіжність із чеком показується як звичайно.
  void _adjustEdited(_FLine l) {
    if (!l.adjust || !_autoAdjust) return;
    _autoAdjust = false;
    final d = _declared;
    final t = _tableSum;
    if (d != null && (d - t).abs() >= 0.015) {
      _receiptOk = false;
      _receiptSoft = false;
      _receiptNote = tr.receiptMismatch(tr.receiptRows(_receiptRows), uah(d), uah(t));
    }
  }

  StockItem? _stockByName(String name) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final i in _stock) {
      if (i.name.trim().toLowerCase() == key) return i;
    }
    return null;
  }

  /// Для рядка «на склад» з наявною номенклатурою одиниця береться зі складу.
  void _applyStockUnit(_FLine l) {
    if (!l.toStock) return;
    final it = _stockByName(l.name.text);
    if (it == null) return;
    // продаж меду: можна в кг або в літрах (перераховується), решта - як на складі
    final keep = !_expense &&
        (it.unit == 'кг' || it.unit == 'л') &&
        (l.unit == 'кг' || l.unit == 'л');
    if (!keep) l.unit = it.unit;
  }

  void _pickCategory(FinCategory c) {
    setState(() {
      _catId = c.id;
      for (final l in _lines) {
        if (!l.touched) l.toStock = c.toStock;
        _applyStockUnit(l);
      }
    });
  }

  Future<void> _newCategory() async {
    final id = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => FinCategoryScreen(repo: repo, kind: _kind)));
    if (id == null || id.isEmpty) return;
    await _load();
    if (!mounted) return;
    final c = _cats.where((x) => x.id == id).toList();
    if (c.isNotEmpty) _pickCategory(c.first);
  }

  // ------------------------------------------------------------------- чек

  Future<void> _pickReceipt() async {
    final path = await shootReceipt(context, widget.repo, camera: true);
    if (path == null || !mounted) return;
    await _recognize(path);
  }

  Future<void> _recognize(String path) async {
    if (!_ocr.supported) {
      setState(() {
        _reading = false;
        _hasReceipt = true;
        _receiptOk = false;
        _receiptNote = tr.receiptOnPhoneOnly;
      });
      return;
    }
    FocusScope.of(context).unfocus(); // поле суми на цей час зникає - клавіатура теж
    setState(() {
      _reading = true;
      _scanFailed = false;
      _marked = null;
      _markFail = null;
      _markSkip = null;
      _receiptNote = null;
      _receiptSoft = false;
    });
    try {
      // спершу нечітка розмітка (як у курсовій); не вийшло - розбір тексту
      MarkedReceipt? marked;
      String? markFail;
      String? markSkip;
      try {
        marked = await _ocr.mark(path).timeout(_scanLimit);
        if (marked != null && marked.skipped.isNotEmpty) markSkip = marked.skipped.join('; ');
      } catch (e) {
        markFail = '$e';
      }
      final viewMark = marked; // для перегляду - навіть якщо позицій не знайшлось
      final ReceiptReading reading;
      if (marked != null && (marked.fz.rows.isNotEmpty || marked.fz.total != null || marked.frags.isNotEmpty)) {
        // розмітка основна; текст зі вже прочитаних фрагментів рятує, коли сума розмітки не зійшлась із чеком
        reading = pickReading(marked.fz, marked.texts);
      } else {
        final text = await readReceiptText(_ocr, path).timeout(_scanLimit);
        reading = pickReading(null, [text]);
      }
      final rows = reading.rows;
      final declared = reading.declared;
      if (!mounted) return;
      final cat = _cat;
      setState(() {
        _reading = false;
        _hasReceipt = true;
        _marked = viewMark;
        _markFail = markFail;
        _markSkip = markSkip;
        _declared = declared;
        _receiptRows = rows.length;
        _receiptSoft = false;
        if (rows.isEmpty && _declared == null) {
          _receiptOk = false;
          _receiptNote = tr.receiptNoRows;
          _scanFailed = true;
          return;
        }
        // порожні рядки й старе «Корегування» замінюються розпізнаним
        _lines.removeWhere((l) {
          if (!l.empty && !l.adjust && !l.scanned) return false;
          l.dispose();
          return true;
        });
        for (final r in rows) {
          final l = _FLine(
              name: r.name,
              qty: r.qty,
              unit: r.unit,
              price: r.price,
              toStock: cat?.toStock ?? false,
              scanned: true);
          _applyStockUnit(l);
          _lines.add(l);
        }
        // сума позицій звіряється з чеком; різниця - окремим рядком «Корегування»,
        // а сума операції - як на чеку
        _autoAdjust = _declared != null;
        _sumManual = false;
        _syncSum();
        if (_declared == null) {
          _receiptOk = true;
          _receiptNote = tr.receiptCheck(tr.receiptRows(rows.length));
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _receiptOk = false;
        _receiptNote = tr.receiptFailed;
        _scanFailed = true;
      });
    }
  }

  // ------------------------------------------------------------- запис

  Future<void> _pickDate() async {
    final res = await showAppDatePicker(context, formatDdMmYyyy(_date));
    final d = parseDdMmYyyy(res);
    if (d != null && mounted) setState(() => _date = d);
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _save() async {
    if (_saving || _reading) return;
    final cat = _cat;
    if (_accounts.length > 1 && _account == null) {
      await showInfo(context, tr.finChooseAccountHint);
      return;
    }
    if (cat == null) {
      await showInfo(context, tr.finChooseCategory);
      return;
    }
    final used = [for (final l in _lines) if (!l.empty) l];
    final bad = _editing ? <_FLine>[] : used.where((l) => !l.valid).toList();
    if (bad.isNotEmpty) {
      await showInfo(
          context,
          tr.finBadRows(bad.length),
          title: tr.notRecorded);
      return;
    }
    final typed = _sum.text.trim();
    if (typed.startsWith('-')) {
      await showInfo(context, tr.finNegative, title: tr.notRecorded);
      return;
    }
    var amount = parseAmount(_sum.text) ?? 0;
    if (amount <= 0 && used.isNotEmpty) amount = _tableSum;
    if (!(amount > 0)) {
      await showInfo(context, tr.finEnterSum);
      return;
    }
    final d = _declared;
    if (d != null && !_sumManual && (d - _tableSum).abs() > 0.015) {
      final ok = await showConfirm(context,
          title: tr.finSumMismatch,
          text: tr.finSumMismatchText(uah(_tableSum), uah(d)),
          confirmText: tr.recordAction,
          cancelText: tr.check,
          danger: false);
      if (!ok || !mounted) return;
    }
    final acc = _account;
    final accAmount = acc != null && acc.foreign ? parseAmount(_accAmt.text) : null;
    if (acc != null && acc.foreign && !(accAmount != null && accAmount > 0)) {
      await showInfo(context, tr.finEnterSum);
      return;
    }
    if (_editing) {
      await _saveEdit(cat.id, amount, accAmount);
      return;
    }
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final when = _sameDay(_date, now) ? now : DateTime(_date.year, _date.month, _date.day, 12);
      await repo.addFinOp(
        accountAmount: accAmount,
        kind: _kind,
        categoryId: cat.id,
        amount: amount,
        date: when,
        accountId: _accountId,
        comment: _note.text.trim().isEmpty ? null : _note.text.trim(),
        lines: [
          for (final l in used)
            FinLineInput(
                name: l.name.text.trim(),
                qty: l.qtyValue!,
                unit: l.unit,
                price: l.priceValue!,
                toStock: l.toStock)
        ],
      );
      if (!mounted) return;
      final toStock = used.where((l) => l.toStock).length;
      Navigator.pop(
          context,
          toStock > 0
              ? tr.recordedToStock(_expense, toStock)
              : tr.recorded);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        await showInfo(context, e is StateError ? e.message : tr.recordFailed('$e'),
            title: tr.notRecorded);
      }
    }
  }

  /// Зберегти зміну наявного запису: категорія, рахунок, дата, сума (якщо не з рядків), коментар.
  Future<void> _saveEdit(String categoryId, double amount, double? accountAmount) async {
    final e = widget.edit!;
    setState(() => _saving = true);
    try {
      final when = _sameDay(_date, e.date)
          ? e.date
          : (_sameDay(_date, DateTime.now())
              ? DateTime.now()
              : DateTime(_date.year, _date.month, _date.day, 12));
      await repo.updateFinOp(e.id,
          categoryId: categoryId,
          date: when,
          amount: _locked ? e.amount : amount,
          comment: _note.text,
          accountId: _accountId,
          accountAmount: accountAmount);
      if (!mounted) return;
      Navigator.pop(context, tr.recorded);
    } catch (err) {
      if (mounted) {
        setState(() => _saving = false);
        await showInfo(context, err is StateError ? err.message : tr.recordFailed('$err'),
            title: tr.notRecorded);
      }
    }
  }

  // ------------------------------------------------------------------ вигляд

  Widget _card({required Widget child, EdgeInsets? margin}) => Container(
        margin: margin ?? const EdgeInsets.fromLTRB(16, 16, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
        child: child,
      );

  Widget _sumBlock() {
    final t = _tableSum;
    final cur = parseAmount(_sum.text) ?? 0;
    String? note;
    if (!_editing && _sumManual && t > 0 && (cur - t).abs() > 0.005) {
      note = tr.finFixedByHand(uah(t));
      if (cur < t) note += tr.finDiscount(uah(t - cur));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(children: [
        Text(_sumWrong ? tr.lessonSetIt(formatAmount(_lessonSum)) : tr.sum,
            style: TextStyle(color: _sumWrong ? AppColors.danger : AppColors.textMuted, fontSize: 12)),
        // позначка для уроку: суму вписано - крок іде далі
        if (_inLesson && _sumDone) const TourTarget('fin-sum-done', child: SizedBox.shrink()),
        // з чеком місце суми однакове, поки крутиться, коли є цифра й коли не вийшло: екран не стрибає
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: _reading || _hasReceipt || _scanFailed ? _scanSumHeight : 0),
          child: _reading
              ? _sumWait()
              : Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                  TourRing('fin-sum', radius: 12, child: TextField(
                    key: const ValueKey('fin-sum'),
                    controller: _sum,
                    // клавіатура - лише коли торкнулись суми: екран одразу видно цілим
                    enabled: !_locked,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: thousandsInput,
                    style: TextStyle(color: AppColors.text, fontSize: 34, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      hintText: '0',
                      suffixText: '₴',
                      suffixStyle: TextStyle(color: AppColors.create, fontSize: 28),
                      filled: false,
                      // підказка «не вдалося» займає місце відступів поля - висота та сама
                      contentPadding: _scanFailed ? const EdgeInsets.symmetric(vertical: 2) : null,
                    ),
                    onChanged: _sumTyped,
                    onSubmitted: (_) {
                      if (_inLesson) setState(() => _sumWrong = !_sumDone);
                    },
                  )),
                  if (_scanFailed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(tr.receiptFailedSum,
                          key: const Key('fin-sum-failed'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.caution, fontSize: 12, height: 1.25)),
                    ),
                ]),
        ),
        if (note != null && !_reading)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(
              child: Text(note,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.rename, fontSize: 12.5)),
            ),
            TextButton(
              onPressed: () => setState(() {
                _sumManual = false;
                _syncSum();
              }),
              child: Text(tr.fromTable, style: TextStyle(color: AppColors.create, fontSize: 12.5)),
            ),
          ]),
      ]),
    );
  }

  /// Висота місця суми, коли є чек: поле й два рядки підказки.
  double get _scanSumHeight {
    final s = MediaQuery.textScalerOf(context);
    return s.scale(34) * 1.2 + 32 + s.scale(12) * 1.25 * 2;
  }

  /// Замість суми, поки чек розпізнається.
  Widget _sumWait() => Semantics(
        key: const Key('fin-sum-wait'),
        liveRegion: true,
        child: SizedBox(
          width: double.infinity,
          height: _scanSumHeight,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox.square(
              dimension: 52,
              child: CircularProgressIndicator(
                  strokeWidth: 5, color: AppColors.create, backgroundColor: AppColors.darkBtn),
            ),
            const SizedBox(height: 12),
            Text(tr.receiptReading,
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
          ]),
        ),
      );

  /// Категорій на екрані: 3 колонки у два ряди - п'ять і кнопка «Більше» (чи «+»).
  static const _shownCount = 5;

  /// Перші п'ять категорій; обрана з-за межі семи підміняє останню.
  List<FinCategory> get _shownCats {
    if (_cats.length <= _shownCount) return _cats;
    final top = _cats.take(_shownCount).toList();
    final c = _cat;
    if (c != null && !top.any((x) => x.id == c.id)) top[_shownCount - 1] = c;
    return top;
  }

  Widget _catCircle(
      {required Widget badge,
      required String label,
      required VoidCallback onTap,
      required double width,
      VoidCallback? onLongPress,
      bool selected = false,
      Color? labelColor}) {
    final style = TextStyle(
        color: labelColor ?? AppColors.text, fontSize: 13, fontWeight: selected ? FontWeight.w700 : FontWeight.w600);
    // назва - до двох рядків цілими словами; слово, що саме не вміщується, - «…»
    // (а не розрив посеред); повна назва - утриманням
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: selected ? AppColors.create : Colors.transparent, width: 3),
          ),
          child: badge,
        ),
        const SizedBox(height: 4),
        Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth.isFinite ? box.maxWidth : width;
            return Text(label,
                maxLines: widestWordOf(context, label, style) <= w ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: style.copyWith(height: 1.15));
          }),
        ),
      ]),
    );
  }

  /// Урок: категорія з репліки - ціль кроку («Продаж меду» для доходу, створена людиною - для витрати).
  Widget _lessonCat(FinCategory c, Widget child) =>
      _inLesson && FinLesson.same(c.name, tr.lessonFinCategory)
          ? TourTarget('fin-op-cat', child: child)
          : child;

  Widget _categories() {
    final more = _cats.length > _shownCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr.category, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - 2 * 6) / 3;
          return Wrap(spacing: 6, runSpacing: 8, children: [
            for (final c in _shownCats)
              _lessonCat(c, SizedBox(
                width: w,
                child: _catCircle(
                  width: w,
                  badge: FinBadge(icon: c.icon, color: c.color, size: 56),
                  label: c.name,
                  selected: c.id == _catId,
                  onTap: () => _pickCategory(c),
                  // в уроці довгий дотик - просто дотик (відкрив би чужий екран)
                  onLongPress: _inLesson ? null : () async {
                    await Navigator.of(context).push(MaterialPageRoute<String>(
                        builder: (_) => FinCategoryScreen(repo: repo, category: c)));
                    await _load();
                  },
                ),
              )),
            SizedBox(
              width: w,
              child: _catCircle(
                width: w,
                badge: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: AppColors.darkBtn, shape: BoxShape.circle),
                  child: Icon(more ? TablerIcons.dots : TablerIcons.plus,
                      color: more ? AppColors.text : AppColors.create, size: 28),
                ),
                label: more ? tr.moreCategories : tr.newCategoryShort,
                labelColor: AppColors.create,
                onTap: more ? _allCategories : _newCategory,
              ),
            ),
          ]);
        }),
      ]),
    );
  }

  Future<void> _allCategories() async {
    final often = await repo.oftenFinCategories();
    if (!mounted) return;
    final id = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => FinPickCategoryScreen(categories: _cats, selected: _catId, often: often)));
    if (id == null || !mounted) return;
    if (id == kPickNewCategory) {
      await _newCategory();
      return;
    }
    for (final c in _cats) {
      if (c.id == id) _pickCategory(c);
    }
  }

  // --------------------------------------------------------------- рахунок

  Widget _tile({
    required Widget badge,
    String? caption,
    required String text,
    required VoidCallback onTap,
    EdgeInsets margin = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  }) {
    return Container(
      margin: margin,
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.darkBtn)),
            child: Row(children: [
              badge,
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (caption != null)
                    Text(caption, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                  Text(text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w600)),
                ]),
              ),
              Icon(TablerIcons.chevron_right, color: AppColors.textMuted),
            ]),
          ),
        ),
      ),
    );
  }

  /// Урок: рахунок, створений у ньому, - ціль кроку «Обери «Картка»».
  Widget _lessonAccount(FinAccount a, Widget child) =>
      _inLesson && FinLesson.same(a.name, tr.lessonFinAccount) ? TourTarget('fin-acc-pick', child: child) : child;

  /// Куди йде фокус перед вікном рахунків: інакше після вибору він повертався б у суму, і клавіатура
  /// відкривалась знову.
  final _noField = FocusNode(skipTraversal: true);

  Future<void> _pickAccount() async {
    FocusScope.of(context).requestFocus(_noField);
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 12),
            Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                    color: AppColors.darkBtn, borderRadius: BorderRadius.circular(3))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(tr.chooseAccount,
                    style: TextStyle(
                        color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  for (final a in _accounts)
                    _lessonAccount(a, InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(ctx, a.id),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 60),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: a.id == _accountId ? AppColors.create : Colors.transparent,
                              width: 1.5),
                        ),
                        child: Row(children: [
                          FinBadge(icon: a.icon, color: a.color, size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(a.name,
                                  style: TextStyle(color: AppColors.text, fontSize: 16))),
                          const SizedBox(width: 8),
                          Text(money(_balances[a.id] ?? a.startBalance, a.currency),
                              style: TextStyle(
                                  color: (_balances[a.id] ?? 0) < 0
                                      ? AppColors.danger
                                      : AppColors.textMuted,
                                  fontSize: 15)),
                        ]),
                      ),
                    )),
                  const LessonSlack(), // урок: рахунки - над карткою пасічника
                ],
              ),
            ),
          ]),
        ),
      ),
    );
    if (id == null || !mounted) return;
    setState(() {
      final was = _account?.currency;
      _accountId = id;
      // інша валюта - сума, вписана для попередньої, вже не та
      if (_account?.currency != was) {
        _accManual = false;
        _accAmt.clear();
      }
      _autoAcc();
    });
  }

  Widget _accountTile({EdgeInsets? margin}) {
    final a = _account;
    if (a == null) {
      // ще не обрано - підказка «Оберіть рахунок»
      return _tile(
        badge: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: AppColors.darkBtn, shape: BoxShape.circle),
          child: Icon(TablerIcons.wallet, size: 20, color: AppColors.create),
        ),
        caption: tr.finAccount,
        text: tr.finPickAccountHint,
        onTap: _pickAccount,
        margin: margin ?? const EdgeInsets.fromLTRB(16, 12, 16, 0),
      );
    }
    return _tile(
      badge: FinBadge(icon: a.icon, color: a.color, size: 36),
      caption: tr.finAccount,
      text: a.foreign ? '${a.name} · ${a.currency}' : a.name,
      onTap: _pickAccount,
      margin: margin ?? const EdgeInsets.fromLTRB(16, 12, 16, 0),
    );
  }

  /// Після розпізнавання чека: рахунок і категорія - двома компактними рядками.
  Widget _compactPickers() {
    final c = _cat;
    return Column(children: [
      if (_accounts.length > 1) _accountTile(),
      if (c != null)
        _tile(
          badge: FinBadge(icon: c.icon, color: c.color, size: 36),
          caption: tr.category,
          text: c.name,
          onTap: _allCategories,
        )
      else
        _categories(),
    ]);
  }

  // ------------------------------------------------------------ сканування

  /// Камера - у верхньому правому куті (і для нового запису, і щоб перезняти чек).
  /// Галерея - на екрані камери («З галереї»), окремого значка тут немає.
  /// «Сказати» й «Зняти чек»: два швидкі способи, вписати рукою - нижче.
  Widget _quickRow() {
    Widget tile(String key, IconData icon, String text, VoidCallback onTap) => Expanded(
          child: Material(
            color: AppColors.card,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18), side: BorderSide(color: AppColors.create, width: 2)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey(key),
              onTap: _saving ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 30, color: AppColors.create),
                  const SizedBox(height: 4),
                  Text(text,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.15, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Column(children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            tile('fin-say', TablerIcons.microphone, tr.finSay, _say),
            // чек - це завжди витрата
            if (_expense) ...[
              const SizedBox(width: 10),
              tile('fin-scan-receipt', TablerIcons.camera, tr.finShootReceipt, _pickReceipt),
            ],
          ]),
        ),
        const SizedBox(height: 8),
        Text(tr.finOrType, style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
      ]),
    );
  }

  /// «Цукор тисяча двісті»: сума, категорія й коментар - у форму; зберігає людина сама.
  Future<void> _say() async {
    FocusScope.of(context).unfocus();
    final said = await showSaySheet<SpokenMoney>(context,
        hint: _expense ? tr.finSayExpense : tr.finSayIncome,
        parse: (t) {
          final m = parseMoney(t, [for (final c in _cats) c.name]);
          return m.amount == null ? null : m;
        });
    if (said == null || !mounted) return;
    setState(() {
      _sum.text = formatAmount(said.amount!);
      _sumManual = true;
      _scanFailed = false;
      _autoAcc();
      if (said.note.isNotEmpty) _note.text = said.note;
    });
    final c = said.category;
    if (c != null && c < _cats.length) _pickCategory(_cats[c]);
  }

  Widget _headerActions() {
    // кружечок 44, зона дотику 48 (невидимо)
    Widget btn(Key key, IconData icon, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: TapZone(
            label: tip,
            onTap: _reading || _saving ? null : onTap,
            child: Material(
              color: AppColors.roundBtn,
              shape: const CircleBorder(),
              child: InkWell(
                key: key,
                customBorder: const CircleBorder(),
                onTap: _reading || _saving ? null : onTap,
                child: SizedBox.square(dimension: 44, child: Icon(icon, size: 24, color: AppColors.create)),
              ),
            ),
          ),
        );
    return TourTarget('fin-add-scan', child: Opacity(opacity: _reading ? 0.35 : 1, child: Row(mainAxisSize: MainAxisSize.min, children: [
      btn(const Key('fin-rescan-receipt'), TablerIcons.camera, tr.receiptPhoto, _pickReceipt),
    ])));
  }

  Widget _receiptPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _receiptOk ? AppColors.addObject : _receiptSoft ? AppColors.caution : AppColors.danger),
      ),
      child: Row(children: [
        Icon(
            _receiptOk
                ? TablerIcons.check
                : _receiptSoft
                    ? TablerIcons.info_circle
                    : TablerIcons.alert_triangle,
            size: 20,
            color: _receiptOk ? AppColors.addObject : _receiptSoft ? AppColors.caution : AppColors.danger),
        const SizedBox(width: 8),
        Expanded(
          child: Text('${_receiptNote ?? ''}${_markFail == null ? '' : '\n${tr.receiptMarkupFailed(_markFail!)}'}${_markSkip == null ? '' : '\n${tr.receiptRecoverSkipped(_markSkip!)}'}',
              style: TextStyle(
                  color: _receiptSoft ? AppColors.caution : AppColors.text, fontSize: 12.5, height: 1.3)),
        ),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (_marked != null)
            TextButton(
              key: const Key('receipt-markup'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ReceiptMarkupScreen(marked: _marked!))),
              child: Text(tr.receiptMarkupOpen, style: TextStyle(color: AppColors.create, fontSize: 12.5)),
            ),
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: _pickReceipt,
            child: Text(tr.reshoot, style: TextStyle(color: AppColors.create, fontSize: 12.5)),
          ),
        ]),
      ]),
    );
  }

  Widget _tableHeader() {
    final s = TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 4),
      child: Row(children: [
        SizedBox(width: 34, child: Tooltip(message: _expense ? tr.toStock : tr.fromStock, child: Icon(TablerIcons.package, size: 16, color: AppColors.textMuted))),
        Expanded(flex: 5, child: Text(tr.goods, style: s)),
        const SizedBox(width: 6),
        Expanded(flex: 3, child: Text(tr.qtyShort, style: s)),
        const SizedBox(width: 6),
        Expanded(flex: 3, child: Text(tr.price, style: s)),
        const SizedBox(width: 30),
      ]),
    );
  }

  Widget _nameField(_FLine l, InputDecoration dense, TextStyle style) {
    return RawAutocomplete<String>(
      textEditingController: l.name,
      focusNode: l.focus,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        if (q.isEmpty) return const Iterable<String>.empty();
        return [
          for (final i in _stock)
            if (i.name.toLowerCase().contains(q) && i.name.toLowerCase() != q) i.name
        ].take(6);
      },
      onSelected: (s) => setState(() {
        _applyStockUnit(l);
        _syncSum();
      }),
      fieldViewBuilder: (ctx, ctl, focus, submit) => TextField(
        controller: ctl,
        focusNode: focus,
        style: style,
        minLines: 1,
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        decoration: dense.copyWith(hintText: tr.name),
        onChanged: (_) => setState(() {
          _applyStockUnit(l);
          _syncSum();
        }),
      ),
      optionsViewBuilder: (ctx, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          color: AppColors.popupBg,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200, maxWidth: 260),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (c, i) {
                final o = options.elementAt(i);
                return InkWell(
                  onTap: () => onSelected(o),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Text(o, style: TextStyle(color: AppColors.text, fontSize: 14)),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(_FLine l) {
    const dense =
        InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10));
    final style = TextStyle(color: AppColors.text, fontSize: 13.5);
    const numKb = TextInputType.numberWithOptions(decimal: true);
    final item = l.toStock ? _stockByName(l.name.text) : null;
    final kgl = item != null && !_expense && (item.unit == 'кг' || item.unit == 'л');
    final locked = item != null && !kgl;

    // підказки під рядком
    final hints = <Widget>[];
    if (l.toStock && l.name.text.trim().isNotEmpty) {
      if (item != null) {
        hints.add(Text(tr.inStockAmount('${formatAmount(item.quantity ?? 0)} ${item.unit}'),
            style: TextStyle(color: AppColors.addObject, fontSize: 12)));
        if (!_expense && (l.qtyValue ?? 0) > 0) {
          final q = stockQty(l.unit, item.unit, l.qtyValue!);
          if (l.unit.toLowerCase() != item.unit.toLowerCase()) {
            hints.add(Text(tr.willWriteOff('${formatAmount(q)} ${item.unit}'),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)));
          }
          final have = item.quantity ?? 0;
          if (q > have + 1e-9) {
            hints.add(Text(tr.moreThanStock('${formatAmount(q - have)} ${item.unit}'),
                style: TextStyle(color: AppColors.create, fontSize: 12, fontWeight: FontWeight.w600)));
          }
        }
      } else if (_expense) {
        hints.add(Text(tr.newGoods, style: TextStyle(color: AppColors.create, fontSize: 12)));
      } else {
        hints.add(Text(tr.notInStock,
            style: TextStyle(color: AppColors.danger, fontSize: 12, fontWeight: FontWeight.w600)));
      }
    }
    final pv = l.priceValue;
    if (item != null && pv != null && pv > 0) {
      final last = _prices[item.id];
      if (last != null && (pv > last * 3 || pv < last / 3)) {
        hints.add(Text(tr.checkPrice(formatMoney(last)),
            style: TextStyle(color: AppColors.danger, fontSize: 12, fontWeight: FontWeight.w600)));
      }
    }
    if (l.valid) {
      hints.add(Text(tr.sumOf(uah(l.total)), style: TextStyle(color: AppColors.textMuted, fontSize: 12)));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(
                color: !l.empty && !l.valid ? AppColors.danger : AppColors.darkBtn, width: 1)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(
              width: 34,
              child: IconButton(
                tooltip: _expense ? tr.putToStock : tr.writeOffFromStock,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                icon: Icon(l.toStock ? TablerIcons.package : TablerIcons.package,
                    size: 22, color: l.toStock ? AppColors.addObject : AppColors.textMuted),
                onPressed: l.adjust
                    ? null
                    : () => setState(() {
                          l.toStock = !l.toStock;
                          l.touched = true;
                          _applyStockUnit(l);
                        }),
              ),
            ),
          Expanded(flex: 5, child: _nameField(l, dense, style)),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: TextField(
              controller: l.qty,
              style: style,
              keyboardType: numKb,
              inputFormatters: thousandsInput,
              decoration: dense.copyWith(
                suffixIcon: locked
                    ? Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(TablerIcons.lock, size: 12, color: AppColors.textMuted),
                          const SizedBox(width: 2),
                          Text(l.unit, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                        ]),
                      )
                    : PopupMenuButton<String>(
                        tooltip: tr.unitShort,
                        padding: EdgeInsets.zero,
                        onSelected: (u) => setState(() => l.unit = u),
                        itemBuilder: (_) => [
                          for (final u in (kgl ? const ['кг', 'л'] : {...kStockUnits, l.unit}))
                            PopupMenuItem(value: u, child: Text(u)),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(l.unit,
                              style: TextStyle(
                                  color: AppColors.create,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              ),
              onChanged: (_) {
                _adjustEdited(l);
                _changed();
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: TextField(
              controller: l.price,
              style: l.adjust ? style.copyWith(color: AppColors.caution, fontWeight: FontWeight.w600) : style,
              keyboardType: numKb,
              inputFormatters: thousandsInput,
              decoration: dense.copyWith(hintText: '0'),
              onChanged: (_) {
                _adjustEdited(l);
                _changed();
              },
            ),
          ),
          SizedBox(
            width: 30,
            child: IconButton(
              tooltip: tr.deleteRow,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              icon: Icon(TablerIcons.x, size: 18, color: AppColors.textMuted),
              onPressed: () => setState(() {
                if (!_lines.remove(l)) return; // другий швидкий дотик: рядок уже прибрано
                _adjustEdited(l);
                l.dispose();
                if (_lines.isEmpty) _lines.add(_FLine());
                _syncSum();
              }),
            ),
          ),
        ]),
        if (hints.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 3, 30, 0),
            child: Wrap(spacing: 12, runSpacing: 2, children: hints),
          ),
      ]),
    );
  }

  Widget _table() => _tableView(withAdd: true);

  Widget _tableView({bool withAdd = false}) {
    final t = _tableSum;
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _tableHeader(),
        for (final l in _lines) _row(l),
        if (t > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Align(
                alignment: Alignment.centerRight,
                child: Text(tr.tableOf(uah(t)), style: TextStyle(color: AppColors.textMuted, fontSize: 13))),
          ),
        if (withAdd) ...[
          const SizedBox(height: 8),
          AddButton(
            text: tr.addRow,
            onPressed: () => setState(() => _lines.add(_FLine(toStock: _cat?.toStock ?? false))),
          ),
        ],
      ]),
    );
  }

  /// Коментар до всього запису - одразу під датою, на всю ширину (кнопка таблиці
  /// товарів - четверта плитка в ряду дат, [_dateRow]).
  Widget _noteRow() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              key: const ValueKey('fin-note'),
              controller: _note,
              maxLength: 200,
              maxLines: 1,
              decoration: InputDecoration(
                hintText: tr.commentOptional,
                // довга підказка - у два рядки, а не обрізана
                hintMaxLines: 2,
                counterText: '',
                filled: true,
                fillColor: AppColors.card,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
        ]),
      );

  /// Дата: сьогодні, вчора, «Обрати дату» і (новий запис без чека) «Товари» - таблиця
  /// позицій, рядки «на склад» стають приходом.
  Widget _dateRow() => FinDateRow(
        date: _date,
        onChanged: (d) => setState(() => _date = d),
        onPickCalendar: _pickDate,
        extra: !_editing && !_hasReceipt && !_reading
            ? FinDateExtra(
                key: const Key('fin-table-toggle'),
                icon: TablerIcons.list,
                label: tr.finItemsShort,
                tooltip: tr.finItemsToggle,
                on: _showTable,
                onTap: () => setState(() => _showTable = !_showTable),
              )
            : null,
      );

  /// Рядки запису зі складом - лише перегляд (змінити можна категорію, рахунок, дату, коментар).
  Widget _lockedTable() => IgnorePointer(child: Opacity(opacity: 0.65, child: _tableView()));

  /// Щось уже введено (сума, рядки таблиці чи розпізнаний чек).
  bool get _dirty {
    final e = widget.edit;
    if (e != null) {
      return _catId != e.categoryId ||
          !_sameDay(_date, e.date) ||
          _note.text != (e.comment ?? '') ||
          (!_locked && (parseAmount(_sum.text) ?? 0) != e.amount);
    }
    return (parseAmount(_sum.text) ?? 0) != 0 ||
        _hasReceipt ||
        _note.text.trim().isNotEmpty ||
        _lines.any((l) => !l.empty);
  }

  /// Вихід без збереження: якщо щось введено — спершу перепитати.
  Future<void> _leave() async {
    if (_saving) return;
    // урок: форму закрили - крок назад, без питання (це пісочниця)
    if (_dirty && !_inLesson) {
      final ok = await showConfirm(context,
          title: tr.leaveUnsavedTitle,
          text: tr.leaveUnsavedText,
          confirmText: tr.leave,
          cancelText: tr.stay);
      if (!ok || !mounted) return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // рішення — у _leave (дані могли змінитись без перебудови екрана)
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      // ціль уроку «Фінанси»: форму закрили - урок на крок назад
      child: TourTarget('fin-op-form', child: Scaffold(
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
                title: _editing ? tr.finEditRecord : (_expense ? tr.finExpenseOne : tr.finIncomeOne),
                onBack: _leave,
                decorateBack: (w) => TourTarget('lesson-cancel', child: w),
                // чек уже є - зняти наново можна камерою вгорі праворуч
                trailing: _editing || !(_hasReceipt || _reading) ? null : LessonLock(null, child: _headerActions())),
            Expanded(
              child: LessonCalmScroll(child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  // голосом чи з чека: сума, категорія й коментар впишуться самі
                  if (!_editing && !_reading && !_hasReceipt) LessonLock(null, child: _quickRow()),
                  LessonLock('fin-sum', child: _sumBlock()),
                  if (!_reading) _foreignAmount(),
                  // тонка лінія відділяє суму від рахунку й категорії
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
                    child: Divider(height: 1, color: AppColors.textMuted.withValues(alpha: 0.35)),
                  ),
                  if (_hasReceipt || _reading) ...[
                    _compactPickers(),
                    _dateRow(),
                    _noteRow(),
                    // розпізнаний чек - між коментарем і таблицею товарів
                    if (!_reading) _receiptPanel(),
                  ] else ...[
                    if (_accounts.length > 1)
                      LessonLock(null,
                          child: TourTarget('fin-account',
                              child: _accountTile(margin: const EdgeInsets.fromLTRB(16, 10, 16, 0)))),
                    LessonLock(null, child: _categories()),
                    LessonLock(null, child: _dateRow()),
                    LessonLock(null, child: _noteRow()),
                  ],
                  // таблиця товарів: з розпізнаного чека, за кнопкою біля коментаря чи коли в ній уже щось є
                  // (поки чек розпізнається, її немає: з'являється разом із сумою)
                  if (!_editing && !_reading && (_hasReceipt || _showTable || _lines.any((l) => !l.empty)))
                    _table()
                  else if (_editing && _locked)
                    _lockedTable(),
                  const LessonSlack(),
                ],
              )),
            ),
            // «Зберегти» прикріплена до низу: видно завжди, у тому числі над клавіатурою
            Padding(
              // урок: картка стоїть вище за кнопку - між ними нічого не визирає
              padding: EdgeInsets.fromLTRB(16, _inLesson ? kLessonButtonGap : 8, 16, 12),
              child: LessonLock('fin-op-save', child: TourRing('fin-op-save', radius: 18, child: BigButton(
                key: const ValueKey('fin-op-save'),
                text: tr.save,
                bg: AppColors.accent,
                onPressed: _saving || _reading ? null : _save,
              ))),
            ),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
      )),
    );
  }
}
