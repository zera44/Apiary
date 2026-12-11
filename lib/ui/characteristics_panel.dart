import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/models.dart';
import '../logic/merge_layout.dart';
import 'cell_style.dart';
import 'common.dart';
import '../icons/app_icons.dart';
import 'icons.dart';
import '../tutorial/lesson.dart';
import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';

/// Що показує панель "Характеристики".
class PanelData {
  final String type;
  final String? variant, icon, color;
  final String title;

  /// Параметри у порядку показу з останніми значеннями (null — ще немає).
  final List<(Parameter, String?)> params;

  /// true — об'єкт уже на карті: рядки параметрів тапаються (історія),
  /// є кнопка "Заповнити".
  final bool placed;
  final double? lastUpdated;

  /// Прив'язаний QR-код (для розміщених об'єктів), або null.
  final String? qrCode;

  /// Номер наліпки прив'язаного коду (якщо відомий).
  final int? qrNumber;

  /// Групи параметрів («Конструктор»): таблиця значень ділиться на секції.
  final List<ParamGroup> groups;

  const PanelData({
    required this.type,
    this.variant,
    this.icon,
    this.color,
    required this.title,
    this.params = const [],
    this.placed = false,
    this.lastUpdated,
    this.qrCode,
    this.qrNumber,
    this.groups = const [],
  });
}

Map<String, String> get _typeColorNames => {'hive': tr.colorHiveDefault, 'obstacle': tr.colorObstacleDefault};

String _colorName(String type, String? own) {
  if (own != null && own.isNotEmpty) {
    for (final (hex, name) in objectColorChoices) {
      if (hex.toUpperCase() == own.toUpperCase()) return name;
    }
    return tr.colorOwn;
  }
  return _typeColorNames[type] ?? '';
}

/// Картка «Характеристики» на весь екран (і на карті, і в редакторі шаблону):
/// угорі значок, назва, тип і колір та хрестик; далі плитки (останній огляд,
/// наступний огляд, матка, вулички), групи параметрів рядками зі стрілкою (у
/// розгорнутій - плитки) і «Інше» (QR-код та решта); знизу «Оглянути» / «Без змін».
class CharacteristicsPanel extends StatefulWidget {
  final PanelData data;
  final VoidCallback onClose;
  final VoidCallback? onRename;
  final VoidCallback? onIcon;
  final VoidCallback? onColor;
  final VoidCallback? onEditParams;

  /// Дотик по плашці вулика в шапці - одне вікно «Вигляд» (назва, значок і
  /// колір разом). Без нього - окремо [onRename], [onIcon], [onColor].
  final VoidCallback? onAppearance;

  /// «Оглянуто, змін немає» — лише дата огляду (для вуликів).
  final VoidCallback? onVisited;
  final VoidCallback? onFill;

  /// Урок: підсвітити «Оглянути» медовим ободком.
  final bool highlightFill;

  /// Урок: ключ кнопки «Оглянути» (її дозволено натиснути).
  final Key? fillKey;

  /// Урок із «Навчання»: «Параметри» - ціль уроку (медовий ободок).
  final LessonController? lesson;
  final void Function(String parameterId)? onHistory;

  /// Тап по плитці: швидка правка одного параметра (інакше — [onHistory]).
  final void Function(String parameterId)? onValue;

  /// Тап по плитці QR-коду: порожня — прив'язати, з номером — код і дії.
  final VoidCallback? onQr;

  /// Можна міняти назву, значок і колір (режим редагування / редактор шаблону).
  /// У робочому режимі картка лише показує інформацію.
  final bool editable;

  /// Показувати огляд: «Оглянути», «Без змін», QR-код. У режимі редагування
  /// вони ховаються.
  final bool inspect;

  /// Вкладка «Нотатки» (лише для розміщеного вулика поза уроками); null - без
  /// вкладок, лише характеристики.
  final Widget? notes;
  final int notesCount;

  /// Відкрита вкладка: 0 - характеристики, 1 - нотатки (тримає власник картки,
  /// щоб вона не скидалась при оновленні даних).
  final int tab;
  final ValueChanged<int>? onTab;

  /// Урок: додатковий відступ унизу прокрутки (з-під хмарки пасічника).
  final double bottomPad;

  const CharacteristicsPanel({
    super.key,
    required this.data,
    required this.onClose,
    this.onRename,
    this.onIcon,
    this.onColor,
    this.onEditParams,
    this.onAppearance,
    this.onVisited,
    this.onFill,
    this.highlightFill = false,
    this.fillKey,
    this.lesson,
    this.onHistory,
    this.onValue,
    this.onQr,
    this.editable = true,
    this.inspect = true,
    this.notes,
    this.notesCount = 0,
    this.tab = 0,
    this.onTab,
    this.bottomPad = 0,
  });

  @override
  State<CharacteristicsPanel> createState() => _CharacteristicsPanelState();
}

class _CharacteristicsPanelState extends State<CharacteristicsPanel> {
  /// Розгорнуті групи (ключ - id групи або 'other').
  final Set<String> _open = {};

  /// Урок: групи спершу розгорнуті (пасічник показує, що в них).
  bool _lessonOpened = false;

  PanelData get data => widget.data;

  @override
  Widget build(BuildContext context) {
    final color = fillColor(data.type, data.color);
    final typeText = data.type == 'hive'
        ? tr.hive
        : () {
            final v = obstacleVariantLabel(data.variant);
            return v.isEmpty ? tr.obstacle : tr.obstacleOf(v);
          }();
    final isHive = data.type == 'hive';
    final showActions = isHive && data.placed && widget.inspect;
    final notesTab = widget.notes != null && widget.tab == 1;
    // бічні колонки шапки однакові (плашка по центру); ширші за 64, коли підпис
    // під QR на великому шрифті не вміщується (а не стискається)
    final side = math.max(64.0, textWidthOf(context, _qrLabel, _qrLabelStyle) + 4);

    return Material(
      color: AppColors.panel,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            // ліворуч «назад», по центру плашка вулика (значок, назва, тип і колір),
            // праворуч QR-код - далеко від «назад», не натиснеш випадково
            // звичайно - один ряд; коли підпис під QR не вміщується в 64 (великий
            // шрифт) - «назад» і QR угорі, плашка під ними на всю ширину
            child: side <= 64
                ? Row(children: [
              SizedBox(
                width: side,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CircleIconButton(
                    key: const ValueKey('panel-close'),
                    icon: 'back_arrow',
                    bg: AppColors.roundBtn,
                    iconColor: AppColors.text,
                    size: 40,
                    onPressed: widget.onClose,
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: _plaque(Row(mainAxisSize: MainAxisSize.min, children: [
                    GestureDetector(
                      onTap: widget.editable && widget.onAppearance == null ? widget.onIcon : null,
                      child: SizedBox.square(
                        dimension: 52,
                        child: CustomPaint(
                          painter: _IconBoxPainter(data.type, data.variant, data.icon, color, widget.editable),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        GestureDetector(
                          onTap: widget.editable && widget.onAppearance == null ? widget.onRename : null,
                          child: Text(data.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 2),
                        GestureDetector(
                          onTap: widget.editable && widget.onAppearance == null ? widget.onColor : null,
                          behavior: HitTestBehavior.opaque,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(
                              child: Text('$typeText  ·',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.textMuted),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(_colorName(data.type, data.color),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ])),
                ),
              ),
              SizedBox(
                width: side,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: isHive && data.placed && widget.inspect && widget.onQr != null
                      ? _qrButton()
                      : const SizedBox.shrink(),
                ),
              ),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
              SizedBox(
                width: side,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CircleIconButton(
                    key: const ValueKey('panel-close'),
                    icon: 'back_arrow',
                    bg: AppColors.roundBtn,
                    iconColor: AppColors.text,
                    size: 40,
                    onPressed: widget.onClose,
                  ),
                ),
              ),
                      const Spacer(),
              SizedBox(
                width: side,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: isHive && data.placed && widget.inspect && widget.onQr != null
                      ? _qrButton()
                      : const SizedBox.shrink(),
                ),
              ),
                    ]),
                    const SizedBox(height: 6),
                    Center(
                  child: _plaque(Row(mainAxisSize: MainAxisSize.min, children: [
                    GestureDetector(
                      onTap: widget.editable && widget.onAppearance == null ? widget.onIcon : null,
                      child: SizedBox.square(
                        dimension: 52,
                        child: CustomPaint(
                          painter: _IconBoxPainter(data.type, data.variant, data.icon, color, widget.editable),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        GestureDetector(
                          onTap: widget.editable && widget.onAppearance == null ? widget.onRename : null,
                          child: Text(data.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 2),
                        GestureDetector(
                          onTap: widget.editable && widget.onAppearance == null ? widget.onColor : null,
                          behavior: HitTestBehavior.opaque,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(
                              child: Text('$typeText  ·',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.textMuted),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(_colorName(data.type, data.color),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ])),
                ),
                  ]),
          ),
          if (widget.notes != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: _tabs()),
          const SizedBox(height: 12),
          Expanded(
            child: notesTab
                ? TabSwipe(index: 1, count: 2, onChanged: (i) => widget.onTab?.call(i), child: widget.notes!)
                : _swipe(ListView(
                    // урок: будуємо все одразу - кнопка уроку внизу має існувати,
                    // щоб її підсвітити й прокрутити до неї
                    cacheExtent: widget.lesson != null ? 4000 : null,
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + widget.bottomPad),
                    children: [if (isHive) ..._hiveBody(context)],
                  )),
          ),
          if (showActions && !notesTab)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(children: [
                Expanded(
                  child: HoneyRing(
                    key: widget.fillKey,
                    on: widget.highlightFill,
                    radius: 16,
                    child: PillButton(
                      text: tr.inspect,
                      bg: AppColors.create,
                      fg: AppColors.bg,
                      height: 48,
                      fontSize: 15,
                      width: double.infinity,
                      onPressed: widget.onFill,
                    ),
                  ),
                ),
                if (widget.onVisited != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: PillButton(
                      text: tr.noChanges,
                      bg: AppColors.neutralBtn,
                      fg: AppColors.text,
                      height: 48,
                      fontSize: 15,
                      width: double.infinity,
                      onPressed: widget.onVisited,
                    ),
                  ),
                ],
              ]),
            ),
        ]),
      ),
    );
  }

  /// Плашка вулика - одна кнопка «Вигляд» (якщо є [onAppearance]).
  Widget _plaque(Widget child) => widget.editable && widget.onAppearance != null
      ? Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const ValueKey('panel-appearance'),
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onAppearance,
            child: Padding(padding: const EdgeInsets.all(4), child: child),
          ),
        )
      : child;

  Widget _swipe(Widget child) => widget.notes == null
      ? child
      : TabSwipe(index: 0, count: 2, onChanged: (i) => widget.onTab?.call(i), child: child);

  /// Перемикач «Характеристики | Нотатки»: навпіл; коли на великому шрифті
  /// «Характеристики» не вміщується в половину - ширина за довжиною підпису,
  /// а як і так не вміщуються - одна під одною (текст не стискається).
  Widget _tabs() {
    TextStyle style(int i) => TextStyle(
          color: i == widget.tab ? AppColors.bg : AppColors.textMuted,
          fontWeight: i == widget.tab ? FontWeight.w700 : FontWeight.w500,
          fontSize: 14,
        );
    final labels = [tr.characteristics, tr.notes];
    Widget pill(int i) => GestureDetector(
          key: ValueKey('panel-tab-$i'),
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onTab?.call(i),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: i == widget.tab ? AppColors.create : Colors.transparent,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Text(labels[i], maxLines: 1, softWrap: false, style: style(i)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(22)),
      child: LayoutBuilder(builder: (context, box) {
        // підпис жирним (вибраний) + відступи
        final w = [for (var i = 0; i < 2; i++) textWidthOf(context, labels[i], style(i).copyWith(fontWeight: FontWeight.w700)) + 18];
        if (!box.maxWidth.isFinite || (w[0] <= box.maxWidth / 2 && w[1] <= box.maxWidth / 2)) {
          return Row(children: [Expanded(child: pill(0)), Expanded(child: pill(1))]);
        }
        if (w[0] + w[1] <= box.maxWidth) {
          return Row(children: [
            Expanded(flex: (w[0] * 10).round(), child: pill(0)),
            Expanded(flex: (w[1] * 10).round(), child: pill(1)),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [pill(0), pill(1)]);
      }),
    );
  }

  /// Вміст вулика: чотири головні плитки, групи, «Інше» і «Параметри».
  List<Widget> _hiveBody(BuildContext context) {
    final tap = data.placed ? (widget.onValue ?? widget.onHistory) : null;
    final byId = {for (final e in data.params) e.$1.id: e};
    final used = <String>{};

    (Parameter, String?)? base(String key) {
      for (final e in data.params) {
        if (e.$1.baseKey == key) {
          used.add(e.$1.id);
          return e;
        }
      }
      return null;
    }

    final last = base('visit_start');
    final next = base('visit_left');
    final queen = base('queen_mark');
    final frames = base('bee_frames');

    final top = <Widget>[
      if (last != null) _paramTile(last, tap, icon: TablerIcons.calendar, label: tr.panelLastVisit),
      if (next != null) _nextTile(next, tap),
      if (queen != null) _paramTile(queen, tap, icon: TablerIcons.crown, label: tr.panelQueen),
      if (frames != null) _paramTile(frames, tap, icon: TablerIcons.layout_grid),
    ];

    // групи показують усі свої параметри (і ті, що вже на головних плитках);
    // в «Інше» - лише те, чого немає ні на плитках, ні в групах
    final groups = <(String, String, List<Widget>)>[];
    final grouped = <String>{};
    for (final g in data.groups) {
      final items = [for (final id in g.ids) if (byId[id] != null && grouped.add(id)) byId[id]!];
      if (items.isNotEmpty) groups.add((g.id, g.name, [for (final e in items) _paramTile(e, tap)]));
    }
    final other = <Widget>[
      for (final e in data.params)
        if (!used.contains(e.$1.id) && !grouped.contains(e.$1.id)) _paramTile(e, tap),
    ];
    if (other.isNotEmpty) groups.add(('other', tr.panelOther, other));
    if (widget.lesson != null && !_lessonOpened) {
      _lessonOpened = true;
      _open.addAll([for (final g in groups) g.$1]);
    }

    return [
      if (top.isEmpty && groups.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('-', style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
        ),
      if (top.isNotEmpty) _grid(top),
      for (final (id, name, tiles) in groups) ...[
        const SizedBox(height: 10),
        _groupRow(id, name, tiles.length),
        if (_open.contains(id)) ...[const SizedBox(height: 8), _grid(tiles)],
      ],
      // набір параметрів вулика — внизу інформації
      const SizedBox(height: 16),
      LessonTarget(
        lesson: widget.lesson,
        name: 'panel-params',
        radius: 14,
        child: PillButton(
          text: tr.panelAddParams,
          bg: AppColors.accent,
          height: 44,
          fontSize: 14,
          onPressed: widget.onEditParams,
        ),
      ),
    ];
  }

  Widget _groupRow(String id, String name, int count) {
    final open = _open.contains(id);
    return Material(
      color: AppColors.bgLight,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey('panel-group-$id'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => open ? _open.remove(id) : _open.add(id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(children: [
            Expanded(
              child: Text('$name · $count',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down,
                color: AppColors.create, size: 22),
          ]),
        ),
      ),
    );
  }

  /// Плитки по дві в ряд (непарна остання лишає порожнє місце); на великому
  /// шрифті, коли значення чи слово назви не вміщується в половину, - по одній.
  /// Плитки в ряду однакової висоти, висота росте разом із текстом.
  Widget _grid(List<Widget> tiles) {
    // найширше, що треба плиткам (значення в рядок, слово назви цілим)
    final need = tiles.whereType<_TileBox>().fold(0.0, (a, t) => math.max(a, t.need));
    return LayoutBuilder(builder: (context, box) {
      final per = !box.maxWidth.isFinite || (box.maxWidth - 8) / 2 >= need ? 2 : 1;
      final rows = <Widget>[];
      for (var i = 0; i < tiles.length; i += per) {
        if (i > 0) rows.add(const SizedBox(height: 8));
        rows.add(per == 1
            ? tiles[i]
            : IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: tiles[i]),
                  const SizedBox(width: 8),
                  Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
                ]),
              ));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    });
  }

  static const _tileLabel = TextStyle(fontSize: 13, height: 1.15);
  static const _tileValue = TextStyle(fontSize: 18, fontWeight: FontWeight.bold);

  /// Плитка: кружечок зі значком, назва й значення по центру. Не нижча за 124;
  /// на великому шрифті росте, текст не стискається.
  Widget _tile({
    Key? key,
    required String label,
    required String value,
    required Widget icon,
    Color? circle,
    bool muted = false,
    VoidCallback? onTap,
  }) {
    final need = math.max(textWidthOf(context, value, _tileValue), widestWordOf(context, label, _tileLabel)) + 20;
    return _TileBox(need: need, child: ConstrainedBox(
      key: key,
      constraints: const BoxConstraints(minHeight: 124),
      child: Material(
        color: AppColors.bgLight,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: circle ?? AppColors.darkBtn, shape: BoxShape.circle),
                child: icon,
              ),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: _tileLabel.copyWith(color: AppColors.textMuted)),
              const SizedBox(height: 2),
              Text(value,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _tileValue.copyWith(color: muted ? AppColors.textMuted : AppColors.text)),
            ]),
          ),
        ),
      ),
    ));
  }

  Widget _paramTile((Parameter, String?) e, void Function(String)? tap, {IconData? icon, String? label}) {
    final p = e.$1, v = e.$2;
    final empty = v == null || v.isEmpty;
    Color? circle;
    var glyph = icon ?? TablerIcons.list;
    var text = v == null || v.isEmpty ? '-' : v;
    if (p.baseKey == kQueenMarkKey && v == kQueenAbsent) {
      text = tr.queenAbsent;
    } else if (p.dataType == DataTypes.color && !empty) {
      final c = queenTagChoices.where((x) => x.$1 == v).firstOrNull;
      if (c != null && c.$2 != null) {
        circle = c.$2;
        glyph = TablerIcons.crown;
      }
      if (p.baseKey == kQueenMarkKey) text = queenColorShown(v);
    }
    return _tile(
      key: ValueKey('panel-tile-${p.baseKey ?? p.id}'),
      label: label ?? p.nameWithUnit,
      value: text,
      muted: empty,
      circle: circle,
      icon: Icon(glyph, size: 22, color: circle != null ? const Color(0xFF181310) : AppColors.create),
      onTap: tap == null ? null : () => tap(p.id),
    );
  }

  /// «Наступний огляд»: розрахункова кількість днів до обходу.
  Widget _nextTile((Parameter, String?) e, void Function(String)? tap) {
    final n = int.tryParse(e.$2 ?? '');
    return _tile(
      key: const ValueKey('panel-tile-visit_left'),
      label: tr.panelNextVisit,
      value: n == null ? '-' : (n <= 0 ? tr.today : tr.panelInDays(n)),
      muted: n == null,
      icon: Icon(TablerIcons.clock, size: 22, color: AppColors.create),
      onTap: tap == null ? null : () => tap(e.$1.id),
    );
  }

  /// QR-код у шапці праворуч: не прив'язано - пунктирна рамка й «Прив'язати»
  /// (тап - прив'язати), прив'язано - медовий квадрат і номер наліпки (тап -
  /// сам код, «Інший» і «Відв'язати»).
  String get _qrLabel =>
      data.qrCode == null ? tr.qrBindRow : (data.qrNumber != null ? '№ ${data.qrNumber}' : 'QR');
  static const _qrLabelStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);

  Widget _qrButton() {
    final code = data.qrCode;
    final bound = code != null;
    final label = _qrLabel;
    return GestureDetector(
      key: const ValueKey('panel-qr'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.onQr,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        CustomPaint(
          painter: bound ? null : _DashedBox(AppColors.create),
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bound ? AppColors.create : AppColors.darkBtn,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(TablerIcons.qrcode, size: 30, color: bound ? AppColors.bg : AppColors.create),
          ),
        ),
        const SizedBox(height: 3),
        Text(label,
            maxLines: 1,
            softWrap: false,
            style: _qrLabelStyle.copyWith(color: bound ? AppColors.text : AppColors.create)),
      ]),
    );
  }
}

/// Пунктирна рамка (QR ще не прив'язано).
class _DashedBox extends CustomPainter {
  final Color color;
  _DashedBox(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

class _IconBoxPainter extends CustomPainter {
  final String type;
  final String? variant, icon;
  final Color color;
  final bool editable;
  _IconBoxPainter(this.type, this.variant, this.icon, this.color, this.editable);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    drawBody(canvas, r, Merge.none, color, radius: 8);
    paintAppIcon(canvas, iconNameFor(type, variant, icon), r.center, size.width, size.height,
        AppColors.iconMark);
    if (!editable) return;
    // значок-підказка "олівець": іконку можна змінити
    const br = 11.0;
    final b = Offset(size.width - br * 0.7, size.height - br * 0.7);
    canvas.drawCircle(b, br, Paint()..color = AppColors.roundBtn);
    paintAppIcon(canvas, 'pencil', b, br * 1.3, br * 1.3, AppColors.text);
  }

  @override
  bool shouldRepaint(_IconBoxPainter o) =>
      o.type != type || o.variant != variant || o.icon != icon || o.color != color || o.editable != editable;
}


/// Вікно знизу «Вигляд»: прев'ю й назва, значки свого типу, кольори;
/// «Скасувати» / «Зберегти». Повертає (назва, значок, колір) або null.
/// [withReset] - значок і колір «типові» (редактор шаблону).
Future<({String name, String? icon, String? color})?> showAppearanceSheet(
  BuildContext context, {
  required String type,
  String? variant,
  String? icon,
  String? color,
  required String name,
}) {
  return showModalBottomSheet<({String name, String? icon, String? color})>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.popupBg,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(color: AppColors.create, width: 1.5),
    ),
    builder: (_) => _AppearanceSheet(type: type, variant: variant, icon: icon, color: color, name: name),
  );
}

class _AppearanceSheet extends StatefulWidget {
  final String type;
  final String? variant, icon, color;
  final String name;
  const _AppearanceSheet(
      {required this.type, this.variant, this.icon, this.color, required this.name});

  @override
  State<_AppearanceSheet> createState() => _AppearanceSheetState();
}

class _AppearanceSheetState extends State<_AppearanceSheet> {
  late final _name = TextEditingController(text: widget.name);
  late String? _icon = widget.icon;
  late String? _color = widget.color;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icons = AppIcons.pickableIn(widget.type == 'obstacle' ? 'obstacles' : 'objects');
    final curIcon = iconNameFor(widget.type, widget.variant, _icon);
    final col = fillColor(widget.type, _color);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.textMuted, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            // прев'ю й назва
            Row(children: [
              SizedBox.square(
                key: const ValueKey('appearance-preview'),
                dimension: 60,
                child: CustomPaint(painter: _IconBoxPainter(widget.type, widget.variant, _icon, col, false)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const ValueKey('appearance-name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: AppColors.text, fontSize: 17),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Text(tr.iconChoose, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (key, label) in icons)
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: key == curIcon ? AppColors.create : Colors.transparent, width: 2),
                  ),
                  child: CircleIconButton(
                    key: ValueKey('appearance-icon-$key'),
                    icon: key,
                    bg: AppColors.roundBtn,
                    iconColor: key == curIcon ? AppColors.create : AppColors.text,
                    size: 46,
                    tooltip: label,
                    onPressed: () => setState(() => _icon = key),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            Text('${tr.colorChoose} · ${_colorName(widget.type, _color)}',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (hex, name) in objectColorChoices)
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: hex.toUpperCase() == (_color ?? '').toUpperCase()
                            ? AppColors.text
                            : Colors.transparent,
                        width: 2),
                  ),
                  child: Tooltip(
                    message: name,
                    child: Material(
                      color: Color(int.parse('FF${hex.substring(1)}', radix: 16)),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('appearance-color-$hex'),
                        onTap: () => setState(() => _color = hex),
                        child: const SizedBox.square(dimension: 38),
                      ),
                    ),
                  ),
                ),
            ]),
            // відступ між кольорами й кнопками
            const SizedBox(height: 28),
            Row(children: [
              Expanded(
                child: PillButton(
                  text: tr.cancel,
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  height: 48,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  key: const ValueKey('appearance-save'),
                  text: tr.save,
                  bg: AppColors.create,
                  fg: AppColors.bg,
                  height: 48,
                  onPressed: () {
                    final n = _name.text.trim();
                    Navigator.pop(context, (name: n.isEmpty ? widget.name : n, icon: _icon, color: _color));
                  },
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Плитка з потрібною їй шириною (див. [_CharacteristicsPanelState._grid]).
class _TileBox extends StatelessWidget {
  final double need;
  final Widget child;
  const _TileBox({required this.need, required this.child});
  @override
  Widget build(BuildContext context) => child;
}
