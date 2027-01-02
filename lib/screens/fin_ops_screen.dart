import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/fin_period.dart';
import '../services/fin_export.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/fin_drawer.dart' show FinSection;
import '../ui/fin_export_sheet.dart';
import '../ui/fin_ops_parts.dart';
import '../ui/fin_period_card.dart' show showFinCustomPeriod;
import '../ui/fin_style.dart';
import '../ui/nav_drawer.dart';
import '../ui/theme.dart';
import 'finance_screen.dart' show openFinEntry;

/// Ключі фільтра категорій для записів без категорії й приходу, внесеного на складі.
const _kNoCategory = '__none__';
const _kStock = '__stock__';

/// «Усі» у вікні фільтра.
const _kAll = '';

/// Операції за період випискою: дні картками, фільтр за рахунком і категорією, пошук за весь
/// час. Зі статистики - операції однієї категорії чи рахунку.
class FinHistoryScreen extends StatefulWidget {
  final Repository repo;
  final DateTime from;
  final DateTime to;
  final String title;

  /// 0 - усі, 1 - витрати, 2 - доходи.
  final int filter;
  final String? categoryId;

  /// Лише операції цього рахунку (зі статистики по рахунках).
  final String? accountId;

  /// Лише прихід, внесений на складі.
  final bool onlyStock;

  /// Є - у шапці кнопка «Динаміка за рік» (зі статистики по категорії).
  final VoidCallback? onTrend;
  const FinHistoryScreen(
      {super.key,
      required this.repo,
      required this.from,
      required this.to,
      required this.title,
      this.filter = 0,
      this.categoryId,
      this.accountId,
      this.onlyStock = false,
      this.onTrend});

  /// Усі операції поточного місяця (пункт меню «Операції»).
  factory FinHistoryScreen.thisMonth({Key? key, required Repository repo}) {
    final n = DateTime.now();
    return FinHistoryScreen(
        key: key,
        repo: repo,
        from: DateTime(n.year, n.month, 1),
        to: DateTime(n.year, n.month + 1, 1),
        title: finMonthTitle(n));
  }

  @override
  State<FinHistoryScreen> createState() => _FinHistoryScreenState();
}

class _FinHistoryScreenState extends State<FinHistoryScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  List<FinEntry> _entries = [];
  Map<String, FinCategory> _cats = {};
  Map<String, FinAccount> _accounts = {};
  late int _filter = widget.filter;
  bool _loaded = false;

  /// Дні, у яких розкрито згорнуті «Коригування рахунків».
  final Set<String> _adjOpen = {};

  /// Вибраний період (лише для списку всіх операцій; зі скритих екранів
  /// категорії період заданий ззовні).
  late final FinPeriodSel _sel = _scoped
      ? FinPeriodSel(period: FinPeriod.month, anchor: DateTime(widget.from.year, widget.from.month, 1))
      : finSessionSelNoDay();

  Repository get repo => widget.repo;
  late final bool _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
  bool get _scoped => widget.categoryId != null || widget.accountId != null || widget.onlyStock;

  /// Чип у шапці: рахунок (для категорії) чи категорія (для рахунку); null - усі.
  String? _chip;

  /// Фільтр виписки: рахунок і категорія (разом), null - усі.
  String? _account;
  String? _category;

  /// Рахунки й категорії в порядку, як розставила людина (для вікон фільтра).
  List<FinAccount> _accountList = [];
  List<FinCategory> _catList = [];

  /// Пошук: відкрито поле; шукаємо в усіх записах, а не лише за період.
  bool _search = false;
  final _query = TextEditingController();
  List<FinEntry> _all = [];
  (DateTime, DateTime) get _range => _scoped ? (widget.from, widget.to) : _sel.range;

  @override
  void initState() {
    super.initState();
    repo.stockChanges.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    repo.stockChanges.removeListener(_reload);
    _query.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final cats = await repo.finCategoryMap();
    final accounts = await repo.finAccountMap();
    final (f, t) = _range;
    final list = await repo.listFinEntries(from: f, to: t);
    final all = _search ? await _loadAll() : _all;
    final accountList = await repo.listFinAccounts();
    final catList = await repo.listFinCategories();
    if (!mounted) return;
    setState(() {
      _cats = cats;
      _accounts = accounts;
      _entries = list;
      _all = all;
      _accountList = accountList;
      _catList = catList;
      _loaded = true;
    });
  }

  Future<List<FinEntry>> _loadAll() =>
      repo.listFinEntries(from: DateTime(1970), to: DateTime(DateTime.now().year + 100));

  Future<void> _toggleSearch() async {
    if (_search) {
      FocusManager.instance.primaryFocus?.unfocus();
      _query.clear();
      setState(() => _search = false);
      return;
    }
    setState(() {
      _search = true;
      if (_all.isEmpty) _all = _entries; // поки читається решта
    });
    final all = await _loadAll();
    if (mounted) setState(() => _all = all);
  }

  /// Записи, у яких слово є в назві категорії, коментарі чи товарах.
  List<FinEntry> _found() {
    final q = _query.text.trim().toLowerCase();
    return [
      for (final e in _all)
        if (q.isEmpty ||
            FinEntryTile.nameOf(e, _cats).toLowerCase().contains(q) ||
            (e.comment ?? '').toLowerCase().contains(q) ||
            e.title.toLowerCase().contains(q))
          e
    ];
  }

  static String _catKey(FinEntry e) => e.fromStock ? _kStock : (e.categoryId ?? _kNoCategory);

  FinFilterItem _accountItem(FinAccount a) =>
      (id: a.id, name: a.foreign ? '${a.name} · ${a.currency}' : a.name, icon: a.icon, color: a.color);

  FinFilterItem _categoryItem(String key) => switch (key) {
        _kStock => (id: key, name: kFinStockCategoryName, icon: 'home', color: 'olive'),
        _kNoCategory => (id: key, name: tr.noCategory, icon: 'other', color: 'nut'),
        _ => (
            id: key,
            name: _cats[key]?.name ?? tr.noCategory,
            icon: _cats[key]?.icon ?? 'other',
            color: _cats[key]?.color ?? 'nut'
          ),
      };

  Future<void> _pickAccount() async {
    final ids = {for (final a in _accountList) a.id};
    final r = await showFinPickSheet(context,
        title: tr.finAccount,
        keyPrefix: 'ops-pick-acc',
        selected: _account ?? _kAll,
        groups: [
          (
            null,
            [
              (id: _kAll, name: tr.finAllAccounts, icon: 'wallet', color: 'nut'),
              for (final a in _accountList) _accountItem(a),
              // видалений рахунок, за яким у цьому періоді є записи
              for (final id in {for (final e in _entries) e.accountId})
                if (id != null && !ids.contains(id) && _accounts[id] != null) _accountItem(_accounts[id]!),
            ]
          )
        ]);
    if (r == null || !mounted) return;
    setState(() => _account = r == _kAll ? null : r);
  }

  Future<void> _pickCategory() async {
    final known = {for (final c in _catList) c.id};
    // видалені категорії, «Без категорії» і «Склад» - лише коли в періоді є такі записи
    List<FinFilterItem> group(bool expense) => [
          for (final c in _catList)
            if (c.isExpense == expense) _categoryItem(c.id),
          for (final k in {
            for (final e in _entries)
              if (e.isExpense == expense) _catKey(e)
          })
            if (!known.contains(k)) _categoryItem(k),
        ];
    final exp = _filter == 2 ? const <FinFilterItem>[] : group(true);
    final inc = _filter == 1 ? const <FinFilterItem>[] : group(false);
    final both = exp.isNotEmpty && inc.isNotEmpty;
    final r = await showFinPickSheet(context,
        title: tr.category,
        keyPrefix: 'ops-pick-cat',
        selected: _category ?? _kAll,
        groups: [
          (null, [(id: _kAll, name: tr.finAllCategories, icon: 'other', color: 'nut')]),
          if (exp.isNotEmpty) (both ? tr.expenses : null, exp),
          if (inc.isNotEmpty) (both ? tr.incomes : null, inc),
        ]);
    if (r == null || !mounted) return;
    setState(() => _category = r == _kAll ? null : r);
  }

  /// «Витрати» / «Дохід»: категорія іншого виду разом із ними дала б порожній список - знімається.
  void _setKind(int f) => setState(() {
        _filter = f;
        final c = _cats[_category];
        if (f != 0 && c != null && c.isExpense != (f == 1)) _category = null;
      });

  Future<void> _pickPeriod() async {
    FinFilterItem item(FinPeriod p, String name) => (id: p.name, name: name, icon: 'other', color: 'nut');
    final r = await showFinPickSheet(context,
        title: tr.periodCustom,
        keyPrefix: 'ops-pick-period',
        badges: false,
        selected: _sel.period.name,
        groups: [
          (
            null,
            [
              item(FinPeriod.week, tr.periodWeek),
              item(FinPeriod.month, tr.periodMonth),
              item(FinPeriod.year, tr.periodYear),
              item(FinPeriod.custom, tr.finCustomTitle),
            ]
          )
        ]);
    if (r == null || !mounted) return;
    final p = FinPeriod.values.byName(r);
    // той самий вид: місяць, до якого догортали, лишається
    if (p == _sel.period && p != FinPeriod.custom) return;
    _select(p);
  }

  void _select(FinPeriod p) {
    if (p == FinPeriod.custom) {
      _customPeriod();
      return;
    }
    setState(() => _sel.select(p));
    _reload();
  }

  void _shift(int d) {
    if (!_sel.shift(d)) return;
    setState(() {});
    _reload();
  }

  Future<void> _customPeriod() async {
    final (f, t) = _sel.range;
    final r = await showFinCustomPeriod(context,
        from: f,
        to: DateTime(t.year, t.month, t.day - 1),
        load: (a, b) => repo.listFinEntries(from: a, to: b));
    if (r == null || !mounted) return;
    setState(() => _sel.setCustom(r.$1, r.$2));
    _reload();
  }

  Future<void> _export() async {
    // у файл іде те саме, що у виписці: обраний рахунок і категорія
    final entries = _filtered();
    final (f, _) = _sel.range;
    final choice = await showFinExportSheet(context,
        entries: entries,
        periodTitle: _sel.title,
        from: f,
        lastDay: _sel.lastDay,
        initial: switch (_filter) {
          1 => FinExportKind.expenses,
          2 => FinExportKind.income,
          _ => FinExportKind.all,
        });
    if (choice == null || !mounted) return;
    String? err;
    try {
      final bytes = buildFinWorkbook(
          entries: entries,
          cats: _cats,
          kind: choice.kind,
          accounts: _accounts,
          includeSummary: choice.summary,
          includeComment: choice.comment,
          includeAccount: choice.account);
      err = await shareFinExport(
          bytes: bytes, fileName: finExportFileName(f, _sel.lastDay, choice.kind));
    } catch (e) {
      err = tr.fileBuildFailed('$e');
    }
    if (err != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: SnackText(err, kind: SnackKind.error)));
    }
  }

  /// Записи періоду за обраним рахунком і категорією (витрати й доходи разом).
  List<FinEntry> _filtered() => [
        for (final e in _entries)
          if ((_account == null || e.accountId == _account) && (_category == null || _catKey(e) == _category)) e
      ];

  Widget _tile(FinEntry e) => FinEntryTile(
        entry: e,
        cats: _cats,
        accounts: _accounts,
        onTap: () async {
          if (await openFinEntry(context, repo, e, _cats, accounts: _accounts)) _reload();
        },
      );

  bool _isAdjust(FinEntry e) =>
      !e.fromStock &&
      e.categoryId != null &&
      _cats[e.categoryId]?.name == kFinAdjustName;

  String _signed(double v) => netUah(v);

  /// «Сьогодні, 31 грудня»; рік - лише в пошуку за весь час і коли не цей.
  String _dayTitle(DateTime d) {
    final t = FinPeriodSel.today();
    final day = DateTime(d.year, d.month, d.day);
    final base = tr.finDayHeader(d.day, d.month);
    if (day == t) return '${tr.today}, $base';
    if (day == DateTime(t.year, t.month, t.day - 1)) return '${tr.yesterday}, $base';
    return _search && d.year != t.year ? '$base ${d.year}' : base;
  }

  /// Дні: дата із сумою дня, під нею операції дня карткою; коригування рахунків за день
  /// згорнуті в один рядок (їх бувають десятки по кілька копійок).
  List<Widget> _grouped(List<FinEntry> shown) {
    final out = <Widget>[];
    var i = 0;
    while (i < shown.length) {
      final d = shown[i].date;
      final day = <FinEntry>[];
      while (i < shown.length &&
          shown[i].date.year == d.year &&
          shown[i].date.month == d.month &&
          shown[i].date.day == d.day) {
        day.add(shown[i++]);
      }
      var net = 0.0;
      for (final e in day) {
        if (e.cancelled || e.noStats) continue;
        net += e.isExpense ? -e.amount : e.amount;
      }
      final key = '${d.year}-${d.month}-${d.day}';
      out.add(Padding(
        padding: EdgeInsets.fromLTRB(4, out.isEmpty ? 4 : 12, 4, 5),
        // на великому шрифті підсумок дня переходить під дату, а не вилазить за край
        child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          Text(_dayTitle(d), style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
          Text(_signed(net), style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
        ]),
      ));
      final adj = [for (final e in day) if (_isAdjust(e)) e];
      final group = adj.length >= 2;
      var groupDone = false;
      final rows = <Widget>[];
      for (final e in day) {
        if (!group || !_isAdjust(e)) {
          rows.add(_tile(e));
          continue;
        }
        if (groupDone) continue;
        groupDone = true;
        rows.add(_adjustRow(key, adj));
        if (_adjOpen.contains(key)) {
          for (final a in adj) {
            rows.add(_tile(a));
          }
        }
      }
      out.add(FinDayCard(rows: rows));
    }
    return out;
  }

  /// Угорі виписки: період, «Витрати» й «Дохід», фільтр. Гортається разом зі списком.
  List<Widget> _opsHeader(FinSummary sum) => [
        FinPeriodLine(sel: _sel, onShift: _shift, onTap: _pickPeriod),
        const SizedBox(height: 2),
        FinTotalsTiles(expense: sum.expense, income: sum.income, selected: _filter, onChanged: _setKind),
        const SizedBox(height: 8),
        FinFilterBar(
          account: _accounts[_account] == null ? null : _accountItem(_accounts[_account]!),
          category: _category == null ? null : _categoryItem(_category!),
          onAccount: _pickAccount,
          onCategory: _pickCategory,
          onClearAccount: () => setState(() => _account = null),
          onClearCategory: () => setState(() => _category = null),
        ),
        const SizedBox(height: 6),
      ];

  /// Під пошуком: скільки знайдено й на яку суму.
  Widget _foundLine(List<FinEntry> found) {
    final s = FinSummary.of(found);
    final st = TextStyle(color: AppColors.text, fontSize: 12.5, fontWeight: FontWeight.w600);
    return Padding(
      key: const ValueKey('ops-found'),
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
      child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
        Text(tr.finOpsCountLine(found.where((e) => !e.cancelled).length), style: st),
        Text(_signed(s.income - s.expense), style: st),
      ]),
    );
  }

  Widget _searchField() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
        child: TextField(
          key: const ValueKey('ops-search-field'),
          controller: _query,
          autofocus: true,
          style: TextStyle(color: AppColors.text),
          decoration: InputDecoration(
            hintText: tr.searchHint,
            hintMaxLines: 1,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            prefixIcon: Icon(TablerIcons.search, color: AppColors.textMuted),
            suffixIcon: IconButton(
                key: const ValueKey('ops-search-close'),
                tooltip: tr.close,
                onPressed: _toggleSearch,
                icon: Icon(TablerIcons.x, color: AppColors.create)),
          ),
          onChanged: (_) => setState(() {}),
        ),
      );

  Widget _empty(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 32, 8, 16),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
      );

  /// Виписка: усе одним списком, щоб операціям лишався весь екран.
  Widget _statement() {
    final list = _filtered();
    final shown = [
      for (final e in list)
        if (_filter == 0 || e.isExpense == (_filter == 1)) e
    ];
    return ListView(
      key: const ValueKey('ops-list'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        ..._opsHeader(FinSummary.of(list)),
        if (shown.isEmpty)
          _empty(_entries.isEmpty ? tr.finNoOperations : tr.stockNothingFound)
        else
          ..._grouped(shown),
      ],
    );
  }

  Widget _results() {
    final found = _found();
    return ListView(
      key: const ValueKey('ops-results'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: found.isEmpty ? [_empty(tr.stockNothingFound)] : [_foundLine(found), ..._grouped(found)],
    );
  }

  /// Шапка екрана категорії чи рахунку: назва й динаміка, сума з кількістю операцій
  /// і чипи (рахунки для категорії, категорії для рахунку).
  List<Widget> _scopedHeader(List<FinEntry> inScope, List<FinEntry> shown) {
    final sum = FinSummary.of(shown);
    final net = _filter == 1 ? -sum.expense : (_filter == 2 ? sum.income : sum.income - sum.expense);
    final count = shown.where((e) => !e.cancelled).length;
    final byAccount = widget.accountId != null;
    final keys = <String>[];
    for (final e in inScope) {
      final k = byAccount ? e.categoryId : e.accountId;
      if (k != null && !keys.contains(k)) keys.add(k);
    }
    String name(String k) =>
        (byAccount ? _cats[k]?.name : _accounts[k]?.name) ?? k;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          Expanded(
            child: Text(widget.title,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          if (widget.onTrend != null)
            IconButton(
              key: const ValueKey('ops-trend'),
              tooltip: tr.finTrendYear,
              onPressed: widget.onTrend,
              icon: Icon(TablerIcons.chart_line, color: AppColors.create, size: 24),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Container(
          key: const ValueKey('ops-scope-summary'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr.finOpsCountLine(count),
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            Text(_signed(net),
                style: TextStyle(
                    color: net < 0 ? finColor('terra') : AppColors.text,
                    fontSize: 24,
                    fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
      if (keys.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceButton(text: tr.all, selected: _chip == null, onTap: () => setState(() => _chip = null)),
              for (final k in keys)
                ChoiceButton(
                    key: ValueKey('ops-chip-$k'),
                    text: name(k),
                    selected: _chip == k,
                    onTap: () => setState(() => _chip = k)),
            ]),
          ),
        ),
    ];
  }

  Widget _adjustRow(String key, List<FinEntry> adj) {
    final open = _adjOpen.contains(key);
    final hidden = adj.every((e) => e.noStats);
    final counted = adj.every((e) => !e.noStats);
    return InkWell(
      key: ValueKey('ops-adjust-$key'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => open ? _adjOpen.remove(key) : _adjOpen.add(key)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        child: Row(children: [
          const FinBadge(icon: 'scale', color: 'nut'),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr.finAdjustGroup(adj.length),
                  style: TextStyle(color: AppColors.text, fontSize: 13.5)),
              if (hidden || counted)
                Text(hidden ? tr.finAdjustNotInStats : tr.finAdjustInStatsNote,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
            ]),
          ),
          Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down,
              color: AppColors.create, size: 22),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inScope = [
      for (final e in _entries)
        if (widget.onlyStock
            ? e.fromStock
            : widget.categoryId != null
                ? (!e.fromStock && e.categoryId == widget.categoryId)
                : widget.accountId != null
                    ? e.accountId == widget.accountId
                    : true)
          if (_filter == 0 || (_filter == 1 && e.isExpense) || (_filter == 2 && !e.isExpense)) e
    ];
    final shown = [
      for (final e in inScope)
        if (_chip == null ||
            (widget.accountId != null ? e.categoryId == _chip : e.accountId == _chip))
          e
    ];
    return Scaffold(
      key: _scaffoldKey,
      drawer: NavDrawer(repo: repo, current: NavSection.finances, finSection: FinSection.ops),
      // операції однієї категорії чи рахунку - екран углиб: перемикача частин там немає
      bottomNavigationBar: _scoped ? null : PartBar(repo: repo, part: AppPart.fin),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
              title: tr.finOps,
              onBack: () => Navigator.pop(context),
              onTitleTap: () => _scaffoldKey.currentState?.openDrawer(),
              trailingWidth: _scoped ? null : (_search ? 48 : 96),
              trailing: _scoped
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      FinHeaderButton(
                          key: const ValueKey('ops-search'),
                          icon: TablerIcons.search,
                          label: tr.searchHint,
                          on: _search,
                          onTap: _toggleSearch),
                      if (!_search)
                        FinHeaderButton(
                            icon: TablerIcons.file_spreadsheet,
                            label: tr.finExportTitle,
                            onTap: _loaded ? _export : null),
                    ]),
            ),
            // в уроці шапка їде разом зі списком (нижче): на невисокому екрані покупки інакше
            // не вміщуються між нею й карткою пасічника
            if (_scoped && _inLesson && _loaded && shown.isNotEmpty)
              const SizedBox.shrink()
            else if (_scoped)
              Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _scopedHeader(inScope, shown))
            else if (_search)
              _searchField(),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : !_scoped
                      ? (_search ? _results() : _statement())
                      : shown.isEmpty
                      ? Center(
                          child: Text(tr.finNoOperations, style: TextStyle(color: AppColors.textMuted)))
                      : LessonCalmScroll(child: ListView(
                          padding: EdgeInsets.fromLTRB(_inLesson ? 0 : 16, 0, _inLesson ? 0 : 16, 16),
                          children: _inLesson
                              ? [
                                  ..._scopedHeader(inScope, shown),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: TourTarget('stat-ops',
                                        child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: _grouped(shown))),
                                  ),
                                  const LessonSlack(),
                                ]
                              : _grouped(shown))),
            ),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
