import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../ui/fin_drawer.dart';
import '../ui/nav_drawer.dart';
import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/fin_accounts.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/stock_format.dart';
import '../ui/common.dart';
import '../ui/date_picker.dart';
import '../ui/fin_account_field.dart';
import '../ui/fin_stack_row.dart';
import '../ui/fin_style.dart';
import '../ui/keyboard_dialog.dart';
import '../ui/theme.dart';
import '../ui/thousands_input.dart';
import '../ui/whole_words.dart';

/// Історія переказів між рахунками за місяць; «+» - новий переказ,
/// кошик - видалити переказ.
class FinTransfersScreen extends StatefulWidget {
  final Repository repo;

  /// Відкрито з меню «Фінансів» - головний екран підрозділу (плашка меню, перемикач частин), а не
  /// історія поверх «Рахунків» зі стрілкою «назад».
  final bool section;
  const FinTransfersScreen({super.key, required this.repo, this.section = false});

  @override
  State<FinTransfersScreen> createState() => _FinTransfersScreenState();
}

class _FinTransfersScreenState extends State<FinTransfersScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<FinTransfer> _items = const [];
  Map<String, FinAccount> _accounts = const {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final from = _month;
    final to = DateTime(_month.year, _month.month + 1);
    final list = await widget.repo.listFinTransfers(from: from, to: to);
    final acc = await widget.repo.finAccountMap();
    if (!mounted) return;
    setState(() {
      _items = list;
      _accounts = acc;
      _loaded = true;
    });
  }

  void _shift(int d) {
    setState(() {
      _month = DateTime(_month.year, _month.month + d);
      _loaded = false;
    });
    _reload();
  }

  Future<void> _edit(FinTransfer t) async {
    await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => FinTransferScreen(repo: widget.repo, edit: t)));
    await _reload();
  }

  Future<void> _add() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => FinTransferScreen(repo: widget.repo)));
    await _reload();
  }

  Future<void> _delete(FinTransfer t) async {
    final ok = await showConfirm(context,
        title: tr.finTransfer, text: tr.finTransferDeleteText, confirmText: tr.delete);
    if (!ok) return;
    await widget.repo.deleteFinTransfer(t.id);
    await _reload();
  }

  String _name(String id) => _accounts[id]?.name ?? '?';

  @override
  Widget build(BuildContext context) => Scaffold(
        drawer: widget.section
            ? NavDrawer(repo: widget.repo, current: NavSection.finances, finSection: FinSection.transfers)
            : null,
        bottomNavigationBar: widget.section ? PartBar(repo: widget.repo, part: AppPart.fin) : null,
        body: SafeArea(
          child: Stack(children: [
            ScreenColumn(children: [
              widget.section
                  ? NavTopBar(title: tr.finTransfersMenu)
                  : TopBar(title: tr.finTransfers, onBack: () => Navigator.pop(context)),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                    tooltip: tr.earlier,
                    onPressed: () => _shift(-1),
                    icon: Icon(TablerIcons.chevron_left, color: AppColors.text, size: 30)),
                Flexible(
                  child: Text(finMonthTitle(_month),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                    tooltip: tr.later,
                    onPressed: () => _shift(1),
                    icon: Icon(TablerIcons.chevron_right, color: AppColors.text, size: 30)),
              ]),
              Expanded(
                child: !_loaded
                    ? const Center(child: CircularProgressIndicator())
                    : _items.isEmpty
                        ? Center(
                            child: Text(tr.finNoTransfers,
                                style: TextStyle(color: AppColors.textMuted, fontSize: 15)))
                        : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                            for (final t in _items)
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  key: ValueKey('fin-transfer-${t.id}'),
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _edit(t),
                                  child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                                decoration: BoxDecoration(
                                    color: AppColors.card, borderRadius: BorderRadius.circular(16)),
                                child: finBigFont(context)
                                    // великий шрифт: рахунки зверху, під ними дата й сума ([FinStackRow])
                                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Expanded(
                                          child: FinStackRow(
                                            key: ValueKey('fin-transfer-stack-${t.id}'),
                                            badge: Icon(TablerIcons.arrows_left_right, color: AppColors.create, size: 28),
                                            name: Text('${_name(t.fromId)} → ${_name(t.toId)}',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(color: AppColors.text, fontSize: 16)),
                                            nameText: '${_name(t.fromId)} → ${_name(t.toId)}',
                                            left: Text(
                                                '${finDay(t.date)}${(t.comment ?? '').isEmpty ? '' : ' · ${t.comment}'}',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                                            leftFlexible: true,
                                            right: Text(money(t.amount, _accounts[t.fromId]?.currency ?? kFinUah),
                                                style: TextStyle(
                                                    color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w600)),
                                            below: t.toAmount == null
                                                ? null
                                                : Text('→ ${money(t.toAmount!, _accounts[t.toId]?.currency ?? kFinUah)}',
                                                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                          ),
                                        ),
                                        IconButton(
                                            tooltip: tr.delete,
                                            onPressed: () => _delete(t),
                                            icon: Icon(TablerIcons.trash, color: AppColors.textMuted)),
                                      ])
                                    : Row(children: [
                                  Icon(TablerIcons.arrows_left_right, color: AppColors.create, size: 28),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    // на великому шрифті сума під назвами рахунків (назва не рветься)
                                    child: NameValueRow(
                                      name: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${_name(t.fromId)} → ${_name(t.toId)}',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: AppColors.text, fontSize: 16)),
                                      Text(
                                          '${finDay(t.date)}${(t.comment ?? '').isEmpty ? '' : ' · ${t.comment}'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                                    ]),
                                      nameText: '${_name(t.fromId)} → ${_name(t.toId)}',
                                      nameStyle: const TextStyle(fontSize: 16),
                                      trailingTexts: [
                                        (money(t.amount, _accounts[t.fromId]?.currency ?? kFinUah),
                                            const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                      ],
                                      trailing: [Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                    Text(money(t.amount, _accounts[t.fromId]?.currency ?? kFinUah),
                                        style: TextStyle(
                                            color: AppColors.text,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600)),
                                    if (t.toAmount != null)
                                      Text('→ ${money(t.toAmount!, _accounts[t.toId]?.currency ?? kFinUah)}',
                                          style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                  ])],
                                    ),
                                  ),
                                  IconButton(
                    tooltip: tr.delete,
                                      onPressed: () => _delete(t),
                                      icon: Icon(TablerIcons.trash, color: AppColors.textMuted)),
                                ]),
                              ),
                                ),
                              ),
                          ]),
              ),
            ]),
            AddFab(label: tr.finTransferNew, onPressed: _add),
            const Positioned.fill(child: ScreenFrame()),
          ]),
        ),
      );
}

/// Новий переказ (або виправлення наявного): угорі обидва рахунки однією карткою, сума по
/// центру, дата й коментар двома кнопками, «Додати» - одразу над клавіатурою. Клавіатура
/// відкривається лише дотиком по сумі.
class FinTransferScreen extends StatefulWidget {
  final Repository repo;

  /// Переказ, що виправляється; null - новий.
  final FinTransfer? edit;
  const FinTransferScreen({super.key, required this.repo, this.edit});

  @override
  State<FinTransferScreen> createState() => _FinTransferScreenState();
}

class _FinTransferScreenState extends State<FinTransferScreen> {
  List<FinAccount> _accounts = const [];
  String? _from;
  String? _to;
  final _sum = TextEditingController();
  final _toSum = TextEditingController();
  final _comment = TextEditingController();
  final _sumFocus = FocusNode();
  final _scroll = ScrollController();

  /// Скільки висоти треба вигляду; дізнаємось, коли не вмістилось. 0 - повний із великими рядками
  /// рахунків, 1 - рядки звичайні, 2 - ще й дата й коментар значками обабіч суми, 3 - рахунки
  /// одним рядком (найнижчі телефони з клавіатурою).
  final Map<int, double> _need = {};
  Map<String, double> _rates = const {kFinUah: 1};
  Map<String, double> _balances = {};

  /// Сума зарахування виправлена вручну - більше не рахується за курсом.
  bool _toManual = false;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.repo.defaultFinAccountId();
    final list = await widget.repo.listFinAccounts();
    final rates = await widget.repo.finRates();
    final balances = await widget.repo.finAccountBalances();
    if (!mounted) return;
    setState(() {
      _accounts = list;
      _balances = balances;
      _rates = rates;
      // рахунки в новому переказі не обрані наперед: людина ставить обидва сама
      final e = widget.edit;
      if (e != null) {
        _from = e.fromId;
        _to = e.toId;
        _sum.text = formatMoney(e.amount);
        if (e.toAmount != null) {
          _toSum.text = formatMoney(e.toAmount!);
          _toManual = true;
        }
        _date = e.date;
        _comment.text = e.comment ?? '';
      }
    });
    // свіжі курси НБУ, якщо є інтернет
    await widget.repo.refreshFinRates();
    final fresh = await widget.repo.finRates();
    if (!mounted) return;
    setState(() {
      _rates = fresh;
      _autoTo(); // суму вже вписали, а курсу ще не було
    });
  }

  /// Найповніший вигляд, що вміщується в [height] без прокрутки (нічого не ховається наполовину).
  int _view(double height) {
    var v = 0;
    while (v < 3 && (_need[v] ?? 0) > height + 0.5) {
      v++;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || v == 3 || !_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
      final more = _scroll.position.maxScrollExtent;
      if (more > 0.5) setState(() => _need[v] = height + more);
    });
    return v;
  }

  /// Дотик по сумі: курсор і клавіатура (сама вона не відкривається). Клавіатуру сховали кнопкою
  /// телефона - курсор лишився, тож її треба покликати ще раз.
  void _askSum() {
    if (_sumFocus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _sumFocus.requestFocus();
    }
  }

  /// Вибір рахунку. Того, що вже стоїть з іншого боку, у списку немає: на той самий рахунок
  /// не переказують (поміняти їх місцями - кнопкою).
  Future<void> _pickAccount({required bool from}) async {
    final other = from ? _to : _from;
    final list = [for (final a in _accounts) if (a.id != other) a];
    if (_accounts.length < 2) {
      await showInfo(context, tr.finTransferNeedTwo);
      return;
    }
    // фокус зняти самим: інакше після вікна клавіатура відкрилась би знову сама
    FocusManager.instance.primaryFocus?.unfocus();
    final id = await pickFinAccount(context,
        accounts: list,
        balances: _balances,
        selected: from ? _from : _to,
        title: from ? tr.transferFromAccount : tr.transferToAccount);
    if (!mounted) return;
    if (id == null) return;
    setState(() {
      _need.clear();
      if (id != (from ? _from : _to)) _toManual = false;
      if (from) {
        _from = id;
      } else {
        _to = id;
      }
      _autoTo();
    });
  }

  void _swap() => setState(() {
        _need.clear();
        final x = _from;
        _from = _to;
        _to = x;
        _toManual = false;
        _autoTo();
      });

  Future<void> _editComment() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctrl = TextEditingController(text: _comment.text);
    final text = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.comment),
        content: TextField(
          key: const ValueKey('fin-transfer-comment-field'),
          controller: ctrl,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          style: TextStyle(color: AppColors.text, fontSize: 16),
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          dialogButtons([
            PillButton(
                text: tr.cancel, bg: AppColors.neutralBtn, fg: AppColors.text, onPressed: () => Navigator.pop(ctx)),
            PillButton(text: tr.save, bg: AppColors.accent, onPressed: () => Navigator.pop(ctx, ctrl.text.trim())),
          ]),
        ],
      ),
    );
    if (!mounted) return;
    if (text != null) setState(() => _comment.text = text);
  }

  FinAccount? _acc(String? id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Рахунки в різних валютах - потрібна ще й сума зарахування.
  bool get _cross {
    final f = _acc(_from), t = _acc(_to);
    return f != null && t != null && f.currency != t.currency;
  }

  /// Сума зарахування за курсом НБУ, поки її не виправили вручну.
  void _autoTo() {
    if (!_cross || _toManual) return;
    final f = _acc(_from)!, t = _acc(_to)!;
    final a = parseAmount(_sum.text);
    final rf = _rates[f.currency], rt = _rates[t.currency];
    if (a == null || rf == null || rt == null) {
      _toSum.text = '';
      return;
    }
    _toSum.text = formatMoney(a * rf / rt);
  }

  @override
  void dispose() {
    _sum.dispose();
    _toSum.dispose();
    _comment.dispose();
    _sumFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await showAppDatePicker(context, formatDdMmYyyy(_date));
    if (!mounted) return;
    final d = parseDdMmYyyy(res);
    if (d != null) setState(() => _date = d);
  }

  String get _dateText {
    final now = DateTime.now();
    if (_sameDay(_date, now)) return tr.today;
    if (_sameDay(_date, daysAgo(now, 1))) return tr.yesterday;
    return _date.year == now.year ? finDay(_date) : formatDdMmYyyy(_date);
  }

  /// Дата чи коментар значком (вигляд 2 і 3): не сьогодні чи є текст - залитий медом.
  Widget _side(Key key, IconData icon, String label, bool on, VoidCallback onTap) => TapZone(
        key: key,
        label: label,
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: on ? AppColors.create : Colors.transparent,
              borderRadius: BorderRadius.circular(PillButton.kRadius),
              border: Border.all(color: on ? AppColors.create : AppColors.neutralBtn)),
          child: Icon(icon, size: 24, color: on ? AppColors.bg : AppColors.create),
        ),
      );

  Widget _sumLine(bool sides) {
    final note = _comment.text.trim();
    return Row(children: [
      sides
          ? _side(const ValueKey('fin-transfer-date'), TablerIcons.calendar, _dateText,
              !_sameDay(_date, DateTime.now()), _pickDate)
          : const SizedBox.shrink(),
      // ключ обов'язковий: коли сусіди стають значками, без нього поле суми створилось би наново,
      // згубило курсор, і клавіатура, щойно з'явившись, сховалась би
      Expanded(key: const ValueKey('fin-transfer-sum-box'), child: _sumRow()),
      sides
          ? _side(const ValueKey('fin-transfer-comment'), TablerIcons.message, note.isEmpty ? tr.comment : note,
              note.isNotEmpty, _editComment)
          : const SizedBox.shrink(),
    ]);
  }

  /// Сума по центру, валюта одразу за нею; дотик будь-де в рядку - курсор у полі.
  Widget _sumRow() {
    final style = TextStyle(color: AppColors.text, fontSize: 32, height: 1.1, fontWeight: FontWeight.w700);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _askSum,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(
            child: IntrinsicWidth(
              child: Semantics(
                label: tr.sum,
                child: TextField(
                  key: const ValueKey('fin-transfer-sum'),
                  controller: _sum,
                  focusNode: _sumFocus,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: thousandsInput,
                  style: style,
                  decoration: InputDecoration(
                    hintText: '0',
                    hintStyle: style.copyWith(color: AppColors.textMuted),
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                  onChanged: (_) => setState(_autoTo),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(currencySymbol(_acc(_from)?.currency ?? kFinUah),
              style: TextStyle(color: AppColors.create, fontSize: 24, height: 1.1, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _options() {
    final note = _comment.text.trim();
    const st = TextStyle(fontSize: 14);
    Widget chip(Key key, IconData icon, String text, String label, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(PillButton.kRadius),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(PillButton.kRadius),
                  border: Border.all(color: AppColors.neutralBtn)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 22, color: AppColors.create),
                const SizedBox(width: 6),
                Flexible(
                    child: Text(text,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: st.copyWith(color: AppColors.text))),
              ]),
            ),
          ),
        );
    final date = chip(const ValueKey('fin-transfer-date'), TablerIcons.calendar, _dateText, tr.pickDate, _pickDate);
    final comment = chip(const ValueKey('fin-transfer-comment'), TablerIcons.message,
        note.isEmpty ? tr.comment : note, tr.comment, _editComment);
    return LayoutBuilder(builder: (context, box) {
      // підпис не вміщується в половину ширини - кнопки одна під одною (сам коментар може бути довгим)
      final need = math.max(textWidthOf(context, _dateText, st), textWidthOf(context, tr.comment, st)) + 46;
      if ((box.maxWidth - 8) / 2 < need) {
        return Column(mainAxisSize: MainAxisSize.min, children: [date, const SizedBox(height: 8), comment]);
      }
      return Row(children: [Expanded(child: date), const SizedBox(width: 8), Expanded(child: comment)]);
    });
  }

  /// Рахунки в різних валютах: скільки зараховано (за курсом НБУ, можна виправити).
  Widget _toSumRow() {
    final st = TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w600);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Flexible(
          child: Text(tr.finTransferTo(_acc(_to)!.currency),
              style: TextStyle(color: AppColors.textMuted, fontSize: 13))),
      const SizedBox(width: 10),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 72),
        child: IntrinsicWidth(
          child: TextField(
            key: const ValueKey('fin-transfer-to-sum'),
            controller: _toSum,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: thousandsInput,
            style: st,
            decoration: const InputDecoration(
                hintText: '0', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
            onChanged: (_) => _toManual = true,
          ),
        ),
      ),
      const SizedBox(width: 6),
      Text(currencySymbol(_acc(_to)!.currency), style: st.copyWith(color: AppColors.create)),
    ]);
  }

  Future<void> _save() async {
    if (_saving) return;
    final from = _from, to = _to;
    if (from == null || to == null || from == to) {
      await showInfo(context, tr.finPickAccounts);
      return;
    }
    final amount = parseAmount(_sum.text) ?? 0;
    if (!(amount > 0)) {
      await showInfo(context, tr.finEnterSum);
      return;
    }
    final toAmount = _cross ? parseAmount(_toSum.text) : null;
    if (_cross && !(toAmount != null && toAmount > 0)) {
      await showInfo(context, tr.finEnterSum);
      return;
    }
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final old = widget.edit;
      // день не змінили - лишаємо справжній час запису
      final when = old != null && _sameDay(_date, old.date)
          ? old.date
          : _sameDay(_date, now)
              ? now
              : DateTime(_date.year, _date.month, _date.day, 12);
      final note = _comment.text.trim();
      if (old == null) {
        await widget.repo.addFinTransfer(
            fromId: from,
            toId: to,
            amount: amount,
            toAmount: toAmount,
            date: when,
            comment: note.isEmpty ? null : note);
      } else {
        await widget.repo.updateFinTransfer(old.id,
            fromId: from,
            toId: to,
            amount: amount,
            toAmount: toAmount,
            date: when,
            comment: note.isEmpty ? null : note);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        await showInfo(context, tr.saveFailed('$e'), title: tr.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Stack(children: [
            ScreenColumn(children: [
              TopBar(
                  title: widget.edit == null ? tr.finTransferNew : tr.finTransferEdit,
                  onBack: () => Navigator.pop(context)),
              Expanded(
                // усе вміщується й над клавіатурою: мало місця - вигляд сам компактніший (_view)
                child: LayoutBuilder(builder: (context, box) {
                  final v = _view(box.maxHeight);
                  return SingleChildScrollView(
                    controller: _scroll,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          FinTransferCard(
                            line: v == 3,
                            big: v == 0,
                            from: _acc(_from),
                            to: _acc(_to),
                            fromBalance: _balances[_from],
                            toBalance: _balances[_to],
                            onFrom: () => _pickAccount(from: true),
                            onTo: () => _pickAccount(from: false),
                            onSwap: _swap,
                          ),
                          Column(mainAxisSize: MainAxisSize.min, children: [
                            _sumLine(v > 1),
                            if (_cross) _toSumRow(),
                          ]),
                          if (v < 2) Padding(padding: const EdgeInsets.only(top: 4), child: _options()),
                        ]),
                      ),
                    ),
                  );
                }),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: PillButton(
                  text: widget.edit == null ? tr.add : tr.save,
                  bg: AppColors.accent,
                  height: 52,
                  radius: 26,
                  fontSize: 17,
                  width: double.infinity,
                  onPressed: _saving ? null : _save,
                ),
              ),
            ]),
            const Positioned.fill(child: ScreenFrame()),
          ]),
        ),
      );
}
