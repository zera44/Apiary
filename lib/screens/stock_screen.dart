import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/services.dart';

import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/stock_format.dart';
import '../services/stock_photos.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/lesson_help_button.dart';
import '../ui/nav_drawer.dart';
import '../ui/first_hints.dart';
import '../ui/keyboard_dialog.dart';
import '../ui/date_picker.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'history_hub_screen.dart' show StockHistoryScreen;
import '../ui/thousands_input.dart';
import '../ui/whole_words.dart';

/// Склад: три вкладки.
/// «Прихід» — плитки номенклатури (з фото), під кожною «Прихід», внизу
/// «Додати номенклатуру». «Прихід і списання» — на кожній плитці «Прихід» і «Списати»; раніше «Вибуття» — номенклатура із залишком, під
/// кожною «Списати». «Переоблік» — «Перерахувати»: фактична кількість,
/// різниця (нестача/надлишок) записується окремо.
///
/// За правилами обліку нічого не перезаписується: кожна операція — окремий
/// запис (дата, кількість, ціна/причина, коментар), а залишок = прихід −
/// вибуття.
class StockScreen extends StatefulWidget {
  final Repository repo;

  /// Вкладка, що відкривається першою.
  final StockOp initialTab;
  const StockScreen({super.key, required this.repo, this.initialTab = StockOp.receive});
  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  List<StockItem>? items;
  bool _busy = false;
  late StockOp _op = widget.initialTab == StockOp.writeOff ? StockOp.receive : widget.initialTab;

  Repository get repo => widget.repo;

  final _grid = ScrollController();

  /// Урок дивиться на весь склад (у т. ч. після «Назад») - список з початку.
  void _lessonScrollTop() {
    if (GuideHost.ringTarget.value == 'stock-list' && _grid.hasClients) {
      _grid.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
    GuideHost.ringTarget.addListener(_lessonScrollTop);
    repo.getMeta('stock_view').then((v) {
      if (mounted && v == 'list') setState(() => _stockList = true);
    });
    _reload();
    // склад змінили не тут (фото перетиснули фоном, операція з фінансів)
    repo.stockChanges.addListener(_reload);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Hints.show(context, repo, Hints.stock);
    });
  }

  // позиції, що видаляються (чекають кінця «Відмінити»): _reload їх не повертає
  final Set<String> _hiding = {};

  Future<void> _reload() async {
    final list = [for (final i in await repo.listStockItems()) if (!_hiding.contains(i.id)) i];
    if (!mounted) return;
    // поля «Фактично», які не чіпали, показують свіжий залишок
    for (final it in list) {
      final base = formatAmount(it.quantity ?? 0);
      final c = _actual[it.id];
      if (c != null && c.text == _actualBase[it.id]) c.text = base;
      _actualBase[it.id] = base;
    }
    setState(() => items = list);
  }

  /// Одна дія за раз (подвійний тап не відкриває два діалоги).
  Future<void> _guard(Future<void> Function() f) async {
    if (_busy) return;
    _busy = true;
    try {
      await f();
    } finally {
      _busy = false;
    }
  }

  bool _inLesson = false;

  /// Урок: пісочниця перед останнім збереженням (нова позиція, списання, прихід) і
  /// те, що було у формі, - «Назад» скасовує запис і знову відкриває заповнену форму.
  ({Map<String, List<Map<String, Object?>>> before, _ItemResult draft})? _addedInLesson;
  final _movedInLesson = <StockOp, ({Map<String, List<Map<String, Object?>>> before, StockItem item, _Move draft})>{};

  Future<bool> _lessonBack(String key) async {
    if (!mounted) return false;
    switch (key) {
      case 'free:stock-item-save':
        final a = _addedInLesson;
        if (a == null) return false;
        await repo.restoreAll(a.before);
        await _reload();
        if (!mounted) return false;
        unawaited(_add(draft: a.draft));
        return true;
      case 'free:stock-move-save':
        final op = _received ? StockOp.receive : StockOp.writeOff;
        final m = _movedInLesson[op];
        if (m == null) return false;
        await repo.restoreAll(m.before);
        await _reload();
        if (!mounted) return false;
        setState(() {
          _wroteOff = false;
          _received = false;
        });
        unawaited(_move(m.item, op, draft: m.draft));
        return true;
      case 'stock-tab-inventory':
        setState(() => _op = StockOp.receive);
        return false;
      case 'stock-view-list':
        setState(() => _stockList = false);
        return false;
    }
    return false;
  }

  Future<void> _add({_ItemResult? draft}) => _guard(() async {
        final res = await showLessonDialog<_ItemResult>(
          context: context,
          // ціль уроку «Склад»: форму закрили - урок на крок назад
          builder: (_) => TourTarget('stock-item-form', child: _ItemDialog(draft: draft)),
        );
        if (res == null || res.delete) return;
        if (_inLesson) _addedInLesson = (before: await repo.dumpAll(), draft: res);
        final id = await repo.addStockItem(res.name, res.unit);
        if (res.photo != null || res.min != null) {
          await repo.updateStockItem(id,
              photo: res.photo != null ? (res.photo,) : null,
              minQuantity: res.min != null ? (res.min,) : null);
        }
        await _reload();
      });

  Future<void> _edit(StockItem it) => _guard(() async {
        final res = await showAppDialog<_ItemResult>(
          context: context,
          builder: (_) => _ItemDialog(item: it),
        );
        if (res == null) return;
        if (res.delete) {
          if (!mounted) return;
          // без підтвердження: позиція зникає одразу, внизу «Відмінити»
          unawaited(deleteWithUndo(
            context,
            message: tr.stockItemDeleted(it.name),
            hide: () {
              _hiding.add(it.id);
              setState(() => items = [...?items]..removeWhere((x) => x.id == it.id));
            },
            restore: () {
              _hiding.remove(it.id);
              _reload();
            },
            commit: () async {
              // фото лишається до прибирання сиріт: воно знадобиться, якщо
              // відновлять резервну копію з цією позицією
              await repo.deleteStockItem(it.id);
              _hiding.remove(it.id);
              if (mounted) await _reload();
            },
          ));
          return;
        } else {
          final photoChanged = res.photo != it.photo;
          await repo.updateStockItem(it.id,
              name: res.name,
              unit: res.unit,
              photo: photoChanged ? (res.photo,) : null,
              minQuantity: res.min != it.minQuantity ? (res.min,) : null);
          // старе фото прибере sweepOrphans (на нього можуть посилатися копії)
        }
        await _reload();
      });

  /// Списання щойно записане: урок «Склад» іде далі лише тоді
  /// (позначка `stock-written-off`), а не після «Скасувати».
  bool _wroteOff = false;
  bool _received = false;

  /// Операція з номенклатурою: прихід, списання або переоблік.
  Future<void> _move(StockItem it, StockOp op, {_Move? draft}) => _guard(() async {
        if (_wroteOff || _received) {
          setState(() {
            _wroteOff = false;
            _received = false;
          });
        }
        final m = await showLessonDialog<_Move>(
          context: context,
          // ціль уроку «Склад»: форму закрили - урок на крок назад
          builder: (_) => TourTarget('stock-move-form', child: _MoveDialog(item: it, op: op, draft: draft)),
        );
        if (m == null) return;
        if (_inLesson) _movedInLesson[op] = (before: await repo.dumpAll(), item: it, draft: m);
        try {
          switch (op) {
            case StockOp.receive:
              await repo.receiveStock(it.id, m.amount, total: m.total!, date: m.date, comment: m.comment);
              if (mounted) setState(() => _received = true);
            case StockOp.writeOff:
              await repo.writeOffStock(it.id, m.amount, date: m.date, comment: m.comment);
              if (mounted) setState(() => _wroteOff = true);
            case StockOp.inventory:
              await repo.inventoryStock(it.id, m.amount, date: m.date, comment: m.comment);
          }
        } on StateError catch (e) {
          if (mounted) await showInfo(context, e.message);
        }
        await _reload();
      });

  Future<void> _history(StockItem it) async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StockHistoryScreen(repo: repo, item: it)));
    await _reload(); // залишок міг змінитись (скасування запису)
  }

  // вигляд складу - плитки чи список - один для обох вкладок (пам'ять цього телефона): у переобліку
  // плитки - по одній позиції, список - усі одразу; і пошук за назвою
  bool _stockList = false;
  String _query = '';
  final TextEditingController _search = TextEditingController();
  final Map<String, TextEditingController> _actual = {};

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    GuideHost.ringTarget.removeListener(_lessonScrollTop);
    _grid.dispose();
    repo.stockChanges.removeListener(_reload);
    _search.dispose();
    for (final c in _actual.values) {
      c.dispose();
    }
    super.dispose();
  }

  // чим поле «Фактично» було заповнене (щоб відрізнити неторкнуте від зміненого)
  final Map<String, String> _actualBase = {};

  TextEditingController _actualFor(StockItem it) {
    final base = formatAmount(it.quantity ?? 0);
    _actualBase.putIfAbsent(it.id, () => base);
    return _actual.putIfAbsent(it.id, () => TextEditingController(text: base));
  }

  /// «Зберегти переоблік»: записуються лише позиції, де фактична
  /// кількість відрізняється від облікової.
  Future<void> _saveInventoryList() => _guard(() async {
        final list = items ?? const <StockItem>[];
        for (final it in list) {
          final c = _actual[it.id];
          if (c == null) continue;
          final v = parseAmount(c.text);
          if (v == null) {
            if (mounted) {
              await showInfo(context, tr.stockActualBad(it.name), title: tr.notSaved);
            }
            return;
          }
          if (!amountFitsUnit(v, it.unit)) {
            if (mounted) {
              await showInfo(context, tr.stockWholeFor(it.name, stockUnit(it.unit)), title: tr.notSaved);
            }
            return;
          }
        }
        var changed = 0;
        for (final it in list) {
          final text = _actual[it.id]?.text ?? '';
          if (text.trim() == _actualBase[it.id]) continue; // не чіпали
          final v = parseAmount(text);
          if (v == null || (v - (it.quantity ?? 0)).abs() < 1e-9) continue;
          await repo.inventoryStock(it.id, v);
          changed++;
        }
        await _reload();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: SnackText(changed == 0
                  ? tr.stockNoDiffs
                  : tr.stockTakeSaved(changed),
                  kind: changed == 0 ? SnackKind.info : SnackKind.done)));
        }
      });

  Widget _inventoryList(List<StockItem> list) => ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final it = list[i];
          final info = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(it.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.bold)),
            Text(tr.byRecords('${formatAmount(it.quantity ?? 0)} ${stockUnit(it.unit)}'),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ]);
          Widget field(String? label) => TextField(
                controller: _actualFor(it),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.end,
                style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
                decoration: InputDecoration(isDense: true, labelText: label, suffixText: stockUnit(it.unit)),
              );
          // «Фактично» з одиницею не вміщується в поле праворуч (великий шрифт) -
          // поле під назвою на всю ширину, підпис над ним
          final style = Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
          final narrow = textWidthOf(context, tr.actually, style) + textWidthOf(context, stockUnit(it.unit), style) + 36 > 110;
          return ListCard(
            height: 64,
            // підпис «Фактично» - над полем (а не на його краю): не налазить на рамку
            child: narrow
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    info,
                    const SizedBox(height: 6),
                    Text(tr.actually, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                    const SizedBox(height: 4),
                    field(null),
                  ])
                : Row(children: [
                    Expanded(child: info),
                    SizedBox(width: 110, child: field(tr.actually)),
                  ]),
          );
        },
      );

  /// Рядок списку складу: фото, назва, залишок і кнопки «−» та «+».
  Widget _stockRow(StockItem it, int i) {
    final qty = it.quantity == null ? '-' : '${formatAmount(it.quantity!)} ${stockUnit(it.unit)}';
    Widget round(Key k, IconData icon, Color bg, VoidCallback? onTap) => TourTarget(
          (k as ValueKey<String>).value,
          child: Material(
            color: onTap == null ? AppColors.darkBtn : bg,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(icon, color: Colors.white, size: 24)),
            ),
          ),
        );
    return TourTarget(
      'stock-tile-$i',
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: it.low ? AppColors.danger : AppColors.darkBtn, width: 2),
        ),
        child: Row(children: [
          InkWell(
            onTap: () => _edit(it),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 44, height: 44, child: StockPhoto(photo: it.photo, thumb: true)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => _edit(it),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.text, fontSize: 15, fontWeight: FontWeight.bold)),
                Text(it.low ? '$qty · ${tr.timeToBuyShort}' : qty,
                    style: TextStyle(
                        color: it.low ? AppColors.danger : AppColors.textMuted, fontSize: 13)),
              ]),
            ),
          ),
          IconButton(
            tooltip: tr.history,
            onPressed: () => _history(it),
            icon: Icon(TablerIcons.history, color: AppColors.textMuted, size: 22),
          ),
          round(ValueKey('stock-out-$i'), TablerIcons.minus, AppColors.danger,
              (it.quantity ?? 0) > 0 ? () => _move(it, StockOp.writeOff) : null),
          const SizedBox(width: 8),
          round(ValueKey('stock-in-$i'), TablerIcons.plus, AppColors.addObject,
              () => _move(it, StockOp.receive)),
        ]),
      ),
    );
  }

  /// Пошук за назвою над позиціями (лише коли їх багато).
  Widget _searchBar() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
        child: TextField(
          key: const ValueKey('stock-search'),
          controller: _search,
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          style: TextStyle(color: AppColors.text, fontSize: 15),
          decoration: InputDecoration(
            isDense: true,
            hintText: tr.searchHint,
            prefixIcon: const Icon(TablerIcons.search, size: 20),
          ),
        ),
      );

  /// Перемикач «плитки / список» - у шапці, поруч із назвою: окремий ряд під вкладками
  /// був майже порожній.
  Widget _viewToggle() => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final list in [false, true])
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: TourTarget(
              list ? 'stock-view-list' : 'stock-view-tiles',
              child: IconButton(
                key: ValueKey(list ? 'stock-view-list' : 'stock-view-tiles'),
                tooltip: list ? tr.stockViewList : tr.stockViewTiles,
                style: IconButton.styleFrom(
                  backgroundColor: _stockList == list ? AppColors.accent : AppColors.darkBtn,
                  minimumSize: const Size(44, 44),
                ),
                icon: Icon(list ? TablerIcons.list : TablerIcons.layout_grid,
                    color: _stockList == list ? Colors.white : AppColors.text),
                onPressed: () {
                  setState(() => _stockList = list);
                  repo.setMeta('stock_view', list ? 'list' : 'tiles');
                },
              ),
            ),
          ),
      ]);

  Widget _tab(String text, StockOp op) => Expanded(
        child: TourTarget('stock-tab-${op.name}', child: PillButton(
          text: text,
          bg: _op == op ? AppColors.accent : AppColors.darkBtn,
          fg: _op == op ? Colors.white : AppColors.text,
          // великий шрифт: «Прихід і списання» у два рядки - вкладка вища
          height: math.max(40, MediaQuery.textScalerOf(context).scale(13) * 1.1 * 2 + 10),
          minHeight: 44,
          fontSize: 13,
          onPressed: () => setState(() => _op = op),
        )),
      );

  @override
  Widget build(BuildContext context) {
    final all = items;
    final list = (all == null || _query.isEmpty)
        ? all
        : [for (final it in all) if (it.name.toLowerCase().contains(_query)) it];
    return Scaffold(
      drawer: NavDrawer(
          repo: widget.repo,
          current: NavSection.stock,
          stockOp: _op,
          onStockOp: (op) => setState(() => _op = op)),
      bottomNavigationBar: PartBar(repo: repo, part: AppPart.stock),
      body: SafeArea(
        child: Stack(children: [
          // урок «Склад»: перший крок підсвічує весь екран складу
          TourTarget('stock-screen', child: ScreenColumn(children: [
            NavTopBar(
                title: tr.stock,
                help: LessonHelpButton(repo: repo, lessonId: 'stock'),
                trailingWidth: (all?.isNotEmpty ?? false) ? 104 : 0,
                trailing: (all?.isNotEmpty ?? false) ? _viewToggle() : null),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(children: [
                // «Прихід» і «Списати» - на кожній плитці, тож одна вкладка
                _tab(tr.stockInOut, StockOp.receive),
                const SizedBox(width: 8),
                _tab(tr.stocktake, StockOp.inventory),
              ]),
            ),
            // на обох вкладках: інакше вписане в «Приході» далі відбирало б позиції й у «Переобліку», а
            // поля вже не видно
            if ((all?.length ?? 0) > 5 || _query.isNotEmpty) _searchBar(),
            Expanded(
              child: TabSwipe(
              index: _op == StockOp.inventory ? 1 : 0,
              count: 2,
              onChanged: (i) => setState(() => _op = i == 1 ? StockOp.inventory : StockOp.receive),
              child: list == null
                  ? const Center(child: CircularProgressIndicator())
                  : list.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                                all!.isNotEmpty
                                    ? tr.stockNothingFound
                                    : _op == StockOp.receive
                                        ? '${tr.stockNoItems}\n${tr.tapPlusToAdd}'
                                        : tr.stockNoItems,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textMuted)),
                          ))
                      : (_op == StockOp.inventory && _stockList)
                          ? _inventoryList(list)
                          : (_op == StockOp.receive && _stockList)
                          ? ListView.separated(
                              padding: const EdgeInsets.fromLTRB(12, 12, 12, AddFab.space),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (_, i) => _stockRow(list[i], i),
                            )
                          : TourTarget('stock-list', child: LayoutBuilder(builder: (context, box) => ValueListenableBuilder<double>(
                          // урок: у кінці запас на висоту картки - нова плитка прокручується над неї
                          valueListenable: LessonSlack.height,
                          builder: (context, slack, _) => GridView.builder(
                          controller: _grid,
                          padding: EdgeInsets.fromLTRB(
                              12, 12, 12, math.max(12 + slack, _op == StockOp.receive ? AddFab.space : 12)),
                          // телефон боком: плитки нижчі за ширину, щоб «Прихід» і
                          // «Списати» було видно без прокрутки
                          gridDelegate: MediaQuery.sizeOf(context).height < 500
                              ? SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 190,
                                  mainAxisSpacing: 14,
                                  crossAxisSpacing: 12,
                                  // висота росте з шрифтом: назва й кнопки не налазять
                                  mainAxisExtent: math.max(200, _tileMinHeight(context)),
                                )
                              : SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: _tileColumns(context, list, box.maxWidth - 24),
                                  mainAxisSpacing: 14,
                                  crossAxisSpacing: 12,
                                  // плитка завжди звичайного розміру (і в уроці): не стискається
                                  childAspectRatio: _tileRatio(context, list, box.maxWidth - 24),
                                ),
                          itemCount: list.length,
                          itemBuilder: (_, i) => TourTarget('stock-tile-$i', child: _tile(list[i], i)),
                        )))),
              ),
            ),
            if (_op == StockOp.inventory && _stockList && (list?.isNotEmpty ?? false))
              Padding(
                padding: const EdgeInsets.all(12),
                child: TourTarget('stock-take-save', child: PillButton(
                  text: tr.stockTakeSave,
                  bg: AppColors.accent,
                  height: 48,
                  radius: 16,
                  width: double.infinity,
                  onPressed: _saveInventoryList,
                )),
              ),
          ])),
          if (_op == StockOp.receive)
            AddFab(label: tr.stockItemAdd, onPressed: _add, wrap: (w) => TourTarget('stock-add', child: w)),
          // урок «Склад»: списання / прихід справді записані (не «Скасувати»)
          if (_wroteOff) const TourTarget('stock-written-off', child: SizedBox.shrink()),
          if (_received) const TourTarget('stock-received', child: SizedBox.shrink()),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }

  /// Найменша висота плитки: назва у два рядки, фото не менше 70, кнопки
  /// (на великому шрифті - одна під одною, підпис може бути у два рядки).
  double _tileMinHeight(BuildContext context, {double photo = 100}) {
    final sc = MediaQuery.textScalerOf(context);
    final name = sc.scale(13) * 1.3 * 2;
    // кнопки - висотою 48 (PillButton.snapHeight), а не 36: інакше фото
    // стискається й «Час докупити», значок і залишок налазять одне на одне
    final btn = math.max(PillButton.snapHeight(36), sc.scale(13) * 1.2 * 2 + 6);
    // фото - не нижче 100: смуга «Час докупити», значок і залишок не налазять
    return name + 5 + photo + 6 + btn * 2 + 6;
  }

  /// Співвідношення сторін плитки: 0.62, але не нижча за [_tileMinHeight].
  double _tileRatio(BuildContext context, List<StockItem> list, double width, {double? fit}) {
    final cols = _tileColumns(context, list, width);
    final w = (width - 12 * (cols - 1)) / cols;
    // урок: плитка не вища за місце над карткою (фото нижче), щоб, прокручена
    // над картку, вона не ховала назви під вкладками
    if (fit != null) {
      final normal = cols == 1 ? _tileMinHeight(context) + w * 0.35 : math.max(w / 0.62, _tileMinHeight(context));
      final h = math.max(_tileMinHeight(context, photo: 56), math.min(normal, fit));
      return w / h;
    }
    // одна колонка (великий шрифт): фото не на весь екран - трохи більше за мінімум
    if (cols == 1) return w / (_tileMinHeight(context) + w * 0.35);
    return math.min(0.62, w / _tileMinHeight(context));
  }

  /// Колонок плиток: як і було - плитка до 170 завширшки; на великому шрифті
  /// менше колонок, щоб найдовше слово назви й підпис кнопки вмістились цілими.
  int _tileColumns(BuildContext context, List<StockItem> list, double width) {
    const name = TextStyle(fontSize: 13, fontWeight: FontWeight.bold);
    const btn = TextStyle(fontSize: 13, fontWeight: FontWeight.w500);
    var need = 0.0;
    for (final it in list) {
      need = math.max(need, widestWordOf(context, it.name, name));
    }
    for (final t in [tr.stockIn, tr.writeOff, tr.recount]) {
      need = math.max(need, textWidthOf(context, t, btn) + 20);
    }
    need += 4;
    final w = width; // без відступів сітки
    final usual = (w / (170 + 12)).ceil();
    final fit = ((w + 12) / (need + 12)).floor();
    return math.max(1, math.min(usual, fit));
  }

  /// Плитка: назва, фото (тап — змінити), залишок і кнопка дії вкладки.
  Widget _tile(StockItem it, [int i = -1]) {
    final qty = it.quantity == null ? '-' : '${formatAmount(it.quantity!)} ${stockUnit(it.unit)}';
    final (text, color) = switch (_op) {
      StockOp.receive => (tr.stockIn, AppColors.addObject),
      StockOp.writeOff => (tr.writeOff, AppColors.danger),
      StockOp.inventory => (tr.recount, AppColors.rename),
    };
    return Column(children: [
      // довга назва - два рядки, повна - утриманням
      Tooltip(
        message: it.name,
        excludeFromSemantics: true,
        child: TourTarget('stock-name-$i', child: Text(it.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.bold))),
      ),
      const SizedBox(height: 5),
      Expanded(
        child: Tooltip(
          message: tr.edit,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              // дійшли до мінімального залишку — червона рамка
              border: Border.all(color: it.low ? AppColors.danger : AppColors.darkBtn, width: 3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _edit(it),
                  child: Stack(children: [
                    Positioned.fill(child: StockPhoto(photo: it.photo)),
                    if (it.low)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        // цілі уроку - самі написи: уся плитка на вузькому телефоні над карткою не вміщується
                        child: TourTarget('stock-low-$i', child: Container(
                          color: AppColors.danger,
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(tr.timeToBuyShort,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        )),
                      ),
                    // кружечок 28 на тому ж місці, зона дотику 48 (невидимо)
                    Positioned(
                      right: -8,
                      top: it.low ? 14 : -8,
                      child: Tooltip(
                        message: tr.history,
                        child: TapZone(
                          label: tr.history,
                          onTap: () => _history(it),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                shape: BoxShape.circle),
                            child: const Icon(TablerIcons.history, size: 20, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: TourTarget('stock-qty-$i', child: Container(
                        color: Colors.black.withValues(alpha: 0.45),
                        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
                        child: Text(qty,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                      )),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      if (_op == StockOp.receive)
        // «Прихід» і «Списати» поруч — не треба шукати вкладку; на великому
        // шрифті, коли не вміщуються, - одна під одною (текст не стискається)
        ButtonRow(
          gap: 6,
          wrap: (k, b) => k == 0 ? TourTarget('stock-in-$i', child: b) : TourTarget('stock-out-$i', child: b),
          buttons: [
            PillButton(
              text: text,
              bg: color,
              height: 36,
              radius: 12,
              fontSize: 13,
              onPressed: () => _move(it, _op),
            ),
            PillButton(
              text: tr.writeOff,
              bg: AppColors.danger,
              height: 36,
              radius: 12,
              fontSize: 13,
              // списати можна лише те, що є на складі
              onPressed: (it.quantity ?? 0) > 0 ? () => _move(it, StockOp.writeOff) : null,
            ),
          ],
        )
      else
        PillButton(
          text: text,
          bg: color,
          height: 36,
          radius: 12,
          width: double.infinity,
          onPressed: () => _move(it, _op),
        ),
    ]);
  }
}

/// Вкладки/операції складу.
enum StockOp { receive, writeOff, inventory }

/// Фото номенклатури або заглушка. [thumb] - мініатюра (маленькі списки);
/// інакше повне фото (плитки складу, перегляд).
class StockPhoto extends StatelessWidget {
  final String? photo;
  final bool thumb;
  const StockPhoto({super.key, required this.photo, this.thumb = false});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: AppColors.bgLight,
      alignment: Alignment.center,
      child: AppIcon('box', color: AppColors.textMuted, size: 44),
    );
    final path = thumb ? StockPhotos.thumbPath(photo) : StockPhotos.fullPath(photo);
    if (path == null) return placeholder;
    return Image.file(File(path),
        fit: BoxFit.cover,
        cacheWidth: thumb ? 200 : 400,
        errorBuilder: (_, _, _) => placeholder);
  }
}

/// Повне фото на весь екран (масштаб пальцями).
Future<void> showStockPhoto(BuildContext context, String photo) {
  final path = StockPhotos.fullPath(photo);
  if (path == null) return Future.value();
  return showAppDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(children: [
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 4,
            child: Center(
              child: Image.file(File(path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      Icon(TablerIcons.photo_off, color: AppColors.textMuted, size: 64)),
            ),
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: SafeArea(
            child: IconButton(
              tooltip: tr.close,
              icon: const Icon(TablerIcons.x, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ),
      ]),
    ),
  );
}

Widget _buttons(List<Widget> buttons) => KeyboardTuck(child: Row(children: [
      for (var i = 0; i < buttons.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: buttons[i]),
      ]
    ]));

class _ItemResult {
  final String name;
  final String unit;
  final String? photo;
  final double? min;
  final bool delete;
  const _ItemResult(this.name, this.unit, this.photo, {this.min, this.delete = false});
}

/// Створення/зміна номенклатури: назва, одиниця виміру, фото.
class _ItemDialog extends StatefulWidget {
  final StockItem? item;

  /// Урок, «Назад» після «Зберегти»: форма вже заповнена.
  final _ItemResult? draft;
  const _ItemDialog({this.item, this.draft});
  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final _name = TextEditingController(text: widget.item?.name ?? widget.draft?.name ?? '');
  late final _custom = TextEditingController(
      text: kStockUnits.contains(widget.item?.unit) ? '' : (widget.item?.unit ?? ''));
  late String? _unit = widget.item == null
      ? widget.draft?.unit
      : (kStockUnits.contains(widget.item!.unit) ? widget.item!.unit : '');
  late String? _photo = widget.item?.photo;
  late final _min = TextEditingController(
      text: widget.item?.minQuantity == null ? '' : formatAmount(widget.item!.minQuantity!));
  String? _error;
  bool _picking = false;

  /// Урок «Склад» приймає лише назву й одиницю з репліки (без різниці великих і малих):
  /// з іншою назвою позиція стала б не на те місце, на яке ведуть дальші кроки.
  bool _inLesson = false;
  bool get _nameDone => _name.text.trim().toLowerCase() == tr.lessonStockItem.toLowerCase();
  bool get _unitDone => _unit == kStockUnits.first;

  /// Урок: вписано не те - підказка червоним на місці підпису поля.
  bool _nameWrong = false, _unitWrong = false;

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
  }

  /// «Назад» у формі: скасовується лише останнє - одиниця, потім назва.
  Future<bool> _lessonBack(String key) async {
    if (!mounted) return false;
    if (key == 'free:stock-unit-pcs') setState(() => _unit = null);
    if (key == 'free:stock-name') setState(_name.clear);
    return false;
  }

  void _nameChanged(String v) {
    setState(() {
      _error = null;
      _nameWrong = _inLesson && !tr.lessonStockItem.toLowerCase().startsWith(v.trim().toLowerCase());
    });
    // вписали саме те, що просить урок, - клавіатуру сховати: далі одиниця
    if (_inLesson && _nameDone) FocusScope.of(context).unfocus();
  }

  /// Фото, зроблене в цьому діалозі (якщо діалог скасують — прибрати).
  String? _fresh;

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    _name.dispose();
    _custom.dispose();
    _min.dispose();
    super.dispose();
  }

  String get _unitValue => _unit == '' ? _custom.text.trim() : (_unit ?? '');

  Future<void> _pick(bool camera) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final path = await StockPhotos.pick(camera: camera);
      if (path == null || !mounted) return;
      if (_fresh != null) await StockPhotos.remove(_fresh);
      if (!mounted) return;
      setState(() {
        _photo = path;
        _fresh = path;
      });
    } catch (e) {
      if (mounted) setState(() => _error = tr.photoFailed('$e'));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _cancel() {
    StockPhotos.remove(_fresh);
    Navigator.pop(context);
  }

  void _save() {
    if (_inLesson && !(_nameDone && _unitDone)) {
      setState(() {
        _nameWrong = !_nameDone;
        _unitWrong = !_unitDone;
      });
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = tr.enterName);
      return;
    }
    if (_unitValue.isEmpty) {
      setState(() => _error = tr.enterUnit);
      return;
    }
    final minText = _min.text.trim();
    final min = minText.isEmpty ? null : parseAmount(minText);
    if (minText.isNotEmpty && min == null) {
      setState(() => _error = tr.stockMinBad);
      return;
    }
    Navigator.pop(context, _ItemResult(name, _unitValue, _photo, min: min));
  }

  /// Три найчастіші одиниці одним рядком, решта - за «⋯» (вікно знизу).
  static const _quick = ['шт', 'кг', 'л'];

  Widget _seg(String label, bool on, VoidCallback onTap, {String? tip}) => Material(
        color: on ? AppColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Tooltip(
            message: tip ?? '',
            child: SizedBox(
              height: 48,
              child: Center(
                child: Text(label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                        color: on ? Colors.white : AppColors.text,
                        fontSize: 15,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
              ),
            ),
          ),
        ),
      );

  Future<void> _moreUnits() async {
    final rest = [for (final u in kStockUnits) if (!_quick.contains(u)) u];
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr.unit, style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final u in rest)
                SizedBox(
                    height: 48,
                    child: _chipFor(ctx, stockUnit(u), u)),
              SizedBox(height: 48, child: _chipFor(ctx, tr.unitOther, '')),
            ]),
          ])),
        ),
      ),
    );
    if (v != null && mounted) {
      setState(() {
        _unit = v;
        _error = null;
      });
    }
  }

  Widget _chipFor(BuildContext ctx, String label, String value) => Material(
        color: _unit == value ? AppColors.accent : AppColors.darkBtn,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.pop(ctx, value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
                widthFactor: 1,
                child: Text(label,
                    style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600))),
          ),
        ),
      );

  /// Одиниця: шт, кг, л і «⋯» (обрана з решти - підписана на місці «⋯»). Не вміщується
  /// одним рядком (великий шрифт, довга одиниця) - «⋯» другим рядком на всю ширину.
  Widget _units(BuildContext context) {
    final inRest = _unit != null && !_quick.contains(_unit);
    final more = !inRest
        ? '⋯'
        : _unit == ''
            ? (_custom.text.trim().isEmpty ? tr.unitOther : _custom.text.trim())
            : stockUnit(_unit!);
    final quick = [
      for (final u in _quick)
        Expanded(
          child: u == kStockUnits.first
              // урок «Склад» підсвічує «шт»
              ? TourRing('stock-unit-pcs', radius: 10, child: _seg(stockUnit(u), _unit == u, () => setState(() {
                    _unit = u;
                    _error = null;
                  })))
              : _seg(stockUnit(u), _unit == u, () => setState(() {
                    _unit = u;
                    _error = null;
                  })),
        ),
    ];
    final moreSeg = _seg(more, inRest, _moreUnits, tip: tr.unitOther);
    return LayoutBuilder(builder: (context, box) {
      const st = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
      final need = [..._quick.map(stockUnit), more].map((t) => textWidthOf(context, t, st) + 16).reduce(math.max);
      final oneRow = need * 4 <= box.maxWidth - 6;
      final bg = BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(12));
      if (oneRow) {
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: bg,
          child: Row(children: [...quick, Expanded(child: moreSeg)]),
        );
      }
      return Column(children: [
        Container(padding: const EdgeInsets.all(3), decoration: bg, child: Row(children: quick)),
        const SizedBox(height: 6),
        Container(padding: const EdgeInsets.all(3), decoration: bg, child: moreSeg),
      ]);
    });
  }

  /// Мінімальний залишок кнопками −/+ (крок 1) і полем посередині (можна вписати).
  Widget _minStepper() => _QtyStepper(
        controller: _min,
        tip: tr.stockMin,
        onChanged: (_) => setState(() => _error = null),
        onBump: (d) {
          final n = math.max(0.0, (parseAmount(_min.text) ?? 0) + d);
          setState(() {
            _min.text = n == 0 ? '' : formatAmount(n);
            _error = null;
          });
        },
      );

  @override
  Widget build(BuildContext context) {
    final edit = widget.item != null;
    // телефон боком: назва вікна й кнопки гортаються разом з полями - окремо вони не вміщались
    final low = MediaQuery.sizeOf(context).height < 480;
    final title = Text(edit ? tr.stockItem : tr.stockItemNew);
    final actions = [
      if (edit)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PillButton(
            text: tr.delete,
            bg: AppColors.danger,
            width: double.infinity,
            onPressed: () => Navigator.pop(
                context, _ItemResult(widget.item!.name, widget.item!.unit, null, delete: true)),
          ),
        ),
      _buttons([
        TourTarget('lesson-cancel',
            child: PillButton(text: tr.cancel, bg: AppColors.neutralBtn, fg: AppColors.text, onPressed: _cancel)),
        TourRing('stock-item-save', radius: 14, child: PillButton(text: tr.save, bg: AppColors.accent, onPressed: _save)),
      ]),
    ];
    return AlertDialog(
      title: low ? null : title,
      scrollable: false,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          // відступ зверху — щоб підпис поля «Назва» не обрізався краєм прокрутки
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (low) ...[
              DefaultTextStyle(style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700), child: title),
              const SizedBox(height: 10),
            ],
            // підпис «Назва» - над полем (як «Одиниця виміру» нижче): ободок уроку його не закриває
            Text(_nameWrong ? tr.lessonEnterIt(tr.lessonStockItem) : tr.name,
                style: TextStyle(color: _nameWrong ? AppColors.danger : AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 6),
            TourRing('stock-name', radius: 12, child: TextField(
              controller: _name,
              autofocus: !edit && widget.draft == null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: TextStyle(color: AppColors.text),
              decoration: InputDecoration(hintText: _inLesson ? tr.lessonTypeHere : null),
              onChanged: _nameChanged,
              onSubmitted: (_) {
                if (_inLesson) setState(() => _nameWrong = !_nameDone);
              },
            )),
            // позначки для уроку «Склад» (крок іде далі, щойно це зроблено)
            if (_nameDone) const TourTarget('stock-name-done', child: SizedBox.shrink()),
            if (_unitDone) const TourTarget('stock-unit-done', child: SizedBox.shrink()),
            const SizedBox(height: 14),
            Text(
                _inLesson && (_unitWrong || _unit != null) && !_unitDone
                    ? tr.lessonSetIt(stockUnit(kStockUnits.first))
                    : tr.unit,
                style: TextStyle(
                    color: _inLesson && (_unitWrong || _unit != null) && !_unitDone
                        ? AppColors.danger
                        : AppColors.textMuted,
                    fontSize: 13)),
            const SizedBox(height: 6),
            _units(context),
            if (_unit == '') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _custom,
                autofocus: true,
                style: TextStyle(color: AppColors.text),
                decoration: InputDecoration(labelText: tr.unitOwn),
                onChanged: (_) => setState(() => _error = null),
              ),
            ],
            const SizedBox(height: 14),
            Text(_unitValue.isEmpty ? tr.stockMin : '${tr.stockMin}, ${stockUnit(_unitValue)}',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 6),
            _minStepper(),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr.stockMinHelper, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ),
            // фото - у картці позиції (нова форма вміщується без прокрутки)
            if (edit) ...[
            const SizedBox(height: 14),
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  // дотик - повне фото
                  child: GestureDetector(
                    onTap: _photo == null ? null : () => showStockPhoto(context, _photo!),
                    child: Tooltip(
                      message: _photo == null ? '' : tr.photoOpen,
                      child: StockPhoto(photo: _photo, thumb: true),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (StockPhotos.cameraSupported)
                    PillButton(
                      text: tr.takePhoto,
                      bg: AppColors.neutralBtn,
                      fg: AppColors.text,
                      height: 34,
                      onPressed: _picking ? null : () => _pick(true),
                    ),
                  if (StockPhotos.cameraSupported) const SizedBox(height: 6),
                  PillButton(
                    text: StockPhotos.cameraSupported ? tr.fromGallery : tr.choosePhoto,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    height: 34,
                    onPressed: _picking ? null : () => _pick(false),
                  ),
                  if (_photo != null) ...[
                    const SizedBox(height: 6),
                    PillButton(
                      text: tr.removePhoto,
                      bg: AppColors.neutralBtn,
                      fg: AppColors.text,
                      height: 34,
                      onPressed: () => setState(() => _photo = null),
                    ),
                  ],
                ]),
              ),
            ]),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            if (low) ...[const SizedBox(height: 14), ...actions],
          ]),
        ),
      ),
      actions: low ? null : actions,
    );
  }
}

/// Кількість: кнопки −/+ (крок 1) і поле посередині - число можна й вписати
/// (як дні в «Налаштувати огляд»).
class _QtyStepper extends StatelessWidget {
  final TextEditingController controller;
  final String tip;
  final ValueChanged<String> onChanged;
  final ValueChanged<int> onBump;
  final ValueChanged<String>? onSubmitted;
  const _QtyStepper({
    super.key,
    required this.controller,
    required this.tip,
    required this.onChanged,
    required this.onBump,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, int d) => Material(
          color: AppColors.neutralBtn,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onBump(d),
            child: Tooltip(
                message: '${d > 0 ? '+' : '−'}1: $tip',
                child: SizedBox(width: 48, height: 48, child: Icon(icon, color: AppColors.text))),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        btn(TablerIcons.minus, -1),
        Expanded(
          child: TextField(
            controller: controller,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: thousandsInput,
            style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: '0',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
            ),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
        btn(TablerIcons.plus, 1),
      ]),
    );
  }
}

/// Результат діалогу операції. [amount] — кількість (для переобліку —
/// фактична кількість), [total] — загальна вартість приходу.
class _Move {
  final double amount;
  final DateTime date;
  final double? total;
  final String? comment;
  const _Move(this.amount, this.date, {this.total, this.comment});
}

/// Діалог операції. Порядок полів: дата (типово сьогодні) → кількість →
/// (для приходу, обов'язково) загальна вартість → коментар. Ціну за одиницю система
/// рахує сама: вартість / кількість.
class _MoveDialog extends StatefulWidget {
  final StockItem item;
  final StockOp op;

  /// Урок, «Назад» після «Зберегти» / «Списати»: форма вже заповнена.
  final _Move? draft;
  const _MoveDialog({required this.item, required this.op, this.draft});
  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  late final _amount = TextEditingController(text: widget.draft == null ? '' : formatAmount(widget.draft!.amount));
  late final _total = TextEditingController(
      text: (widget.draft?.total ?? 0) == 0 ? '' : formatAmount(widget.draft!.total!));
  late final _comment = TextEditingController(text: widget.draft?.comment ?? '');
  late DateTime _date = widget.draft?.date ?? DateTime.now();
  String? _error;

  bool _inLesson = false;

  /// Урок: вписано не ту кількість - підказка червоним на місці підпису.
  bool _qtyWrong = false;

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
  }

  /// «Назад» у формі: стерти кількість - знову «Вкажи … шт».
  Future<bool> _lessonBack(String key) async {
    if (mounted && key == 'free:stock-move-qty') {
      setState(() {
        _amount.clear();
        _qtyWrong = false;
      });
    }
    return false;
  }

  /// Кількість, яку просить урок: списати 5, докупити 10. Іншу урок не приймає.
  double? get _lessonQty => !_inLesson
      ? null
      : switch (op) {
          StockOp.writeOff => 5,
          StockOp.receive => 10,
          StockOp.inventory => null,
        };

  bool get _qtyDone {
    final v = parseAmount(_amount.text), want = _lessonQty;
    return v != null && want != null && (v - want).abs() < 1e-9;
  }

  /// Вписали (не кнопками). Урок: те, що просили, - клавіатуру сховати (далі кнопка), не те - червона підказка.
  void _typed(String v) {
    final want = _lessonQty;
    setState(() {
      _error = null;
      _qtyWrong = want != null && !_qtyDone && !formatAmount(want).startsWith(v.trim());
    });
    if (_qtyDone) FocusScope.of(context).unfocus();
  }

  /// −/+: не менше нуля; списати - не більше залишку, в уроці - не більше, ніж просять.
  /// Переоблік починає з кількості за записами.
  void _bump(int d) {
    final left = widget.item.quantity ?? 0;
    final from = parseAmount(_amount.text) ?? (op == StockOp.inventory ? left : 0);
    var n = math.max(0.0, from + d);
    if (d > 0 && op == StockOp.writeOff) n = math.min(n, math.max(from, left));
    if (d > 0 && _lessonQty != null) n = math.min(n, _lessonQty!);
    setState(() {
      _amount.text = n == 0 && op != StockOp.inventory ? '' : formatAmount(n);
      _error = null;
      _qtyWrong = false;
    });
    if (_qtyDone) FocusScope.of(context).unfocus();
  }

  StockOp get op => widget.op;

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    _amount.dispose();
    _total.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final v = await showAppDatePicker(context, formatDdMmYyyy(_date));
    final d = parseDdMmYyyy(v);
    if (d != null && mounted) setState(() => _date = d);
  }

  /// Ціна за одиницю з того, що введено зараз (або null).
  String? get _unitPrice {
    final a = parseAmount(_amount.text), t = parseAmount(_total.text);
    if (a == null || a == 0 || t == null) return null;
    return '${formatMoney(t / a)} ${tr.currency}/${stockUnit(widget.item.unit)}';
  }

  void _save() {
    final it = widget.item;
    if (_lessonQty != null && !_qtyDone) {
      setState(() => _qtyWrong = true);
      return;
    }
    final v = parseAmount(_amount.text);
    if (v == null || (op != StockOp.inventory && v == 0)) {
      setState(() => _error = op == StockOp.inventory
          ? tr.stockEnterActual
          : tr.stockEnterQty);
      return;
    }
    if (!amountFitsUnit(v, it.unit)) {
      setState(() => _error = tr.wholeFor(stockUnit(it.unit)));
      return;
    }
    if (op == StockOp.writeOff) {
      final left = it.quantity ?? 0;
      if (v > left + 1e-9) {
        setState(() => _error = tr.stockMaxWriteOff('${formatAmount(left)} ${stockUnit(it.unit)}'));
        return;
      }
    }
    double? total;
    if (op == StockOp.receive) {
      // вартість приходу необов'язкова: порожньо - 0 (ціна за одиницю 0)
      total = parseAmount(_total.text) ?? 0;
    }
    final c = _comment.text.trim();
    Navigator.pop(context, _Move(v, _date, total: total, comment: c.isEmpty ? null : c));
  }

  InputDecoration _dec(String? label, {String? suffix}) =>
      InputDecoration(labelText: label, suffixText: suffix, isDense: true);

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final numeric = thousandsInput;
    final (title, button, color) = switch (op) {
      StockOp.receive => (tr.stockIn, tr.save, AppColors.accent),
      StockOp.writeOff => (tr.writeOffNoun, tr.writeOff, AppColors.danger),
      StockOp.inventory => (tr.stocktake, tr.save, AppColors.accent),
    };
    final price = op == StockOp.receive ? _unitPrice : null;
    return AlertDialog(
      title: Text('$title: ${it.name}'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          // з боків - місце для ободка уроку (край прокрутки обрізав би його)
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                op == StockOp.inventory
                    ? tr.byRecords('${formatAmount(it.quantity ?? 0)} ${stockUnit(it.unit)}')
                    : tr.balance('${formatAmount(it.quantity ?? 0)} ${stockUnit(it.unit)}'),
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 10),
            // 1. дата
            Row(children: [
              Text(tr.dateColon, style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
              Expanded(
                child: PillButton(
                  text: formatDdMmYyyy(_date),
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  height: 36,
                  onPressed: _pickDate,
                ),
              ),
            ]),
            const SizedBox(height: 10),
            // 2. кількість (урок «Склад» підсвічує поле)
            // підпис - над полем: медовий ободок уроку не закриває його
            Text(
                _qtyWrong
                    ? tr.lessonSetIt('${formatAmount(_lessonQty!)} ${stockUnit(it.unit)}')
                    // одиниця - в підписі: число рівно посередині між −/+
                    : '${op == StockOp.inventory ? tr.actualQuantity : tr.quantity}, ${stockUnit(it.unit)}',
                style: TextStyle(color: _qtyWrong ? AppColors.danger : AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 6),
            TourRing(
              'stock-move-qty',
              radius: 12,
              child: _QtyStepper(
                key: const ValueKey('stock-move-stepper'),
                controller: _amount,
                tip: op == StockOp.inventory ? tr.actualQuantity : tr.quantity,
                onChanged: _typed,
                onBump: _bump,
                onSubmitted: (_) {
                  if (_lessonQty != null) setState(() => _qtyWrong = !_qtyDone);
                },
              ),
            ),
            if (_qtyDone) const TourTarget('stock-qty-done', child: SizedBox.shrink()),
            const SizedBox(height: 10),
            // 3. загальна вартість (лише прихід) — ціну за одиницю рахує система
            if (op == StockOp.receive) ...[
              LabeledField(
                label: tr.totalCostDefault0,
                suffix: tr.currency,
                field: (label) => TextField(
                  controller: _total,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: numeric,
                  style: TextStyle(color: AppColors.text),
                  decoration: _dec(label, suffix: tr.currency),
                  onChanged: (_) => setState(() => _error = null),
                ),
              ),
              if (price != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(tr.unitPrice(price),
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ),
              const SizedBox(height: 10),
            ],
            // 4. коментар
            LabeledField(
              label: tr.commentOptional,
              field: (label) => TextField(
                controller: _comment,
                style: TextStyle(color: AppColors.text),
                decoration: _dec(label),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
          ]),
        ),
      ),
      actions: [
        _buttons([
          TourTarget('lesson-cancel',
              child: PillButton(
                  text: tr.cancel,
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  onPressed: () => Navigator.pop(context))),
          // урок «Склад» підсвічує «Списати» прямо у вікні
          TourRing('stock-move-save', radius: 14, child: PillButton(text: button, bg: color, onPressed: _save)),
        ]),
      ],
    );
  }
}
