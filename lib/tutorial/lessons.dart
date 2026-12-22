import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/cell_value.dart';
import '../ui/guide_bubble.dart';
import 'lesson.dart';

/// Урок у плитках «Навчання».
class LessonDef {
  final String id;
  final String title;
  final String image;

  /// Ще не готовий (сценарій пишеться) - плитка з позначкою «скоро».
  final bool soon;

  final LessonScript? script;

  /// Пісочниця для уроку з уже зробленими кроками до [LessonController.step]
  /// (щоб «Продовжити» починало з того самого місця). Повертає карту уроку.
  final Future<Apiary> Function(Repository sandbox, LessonController c)? setup;

  /// З якого кроку відновлювати перерваний урок (крок, з якого видно, що
  /// робити, - а не посеред відкритого вікна).
  final int Function(int step) checkpoint;

  /// Скільки кроків в уроці (для відсотка проходження).
  final int steps;

  /// «Назад» з кроку (див. [LessonBackPlan]); на першому кроці - null.
  final LessonBackPlan? Function(int step)? back;

  const LessonDef({
    required this.id,
    required this.title,
    required this.image,
    this.soon = false,
    this.script,
    this.setup,
    this.checkpoint = _same,
    this.steps = 1,
    this.back,
  });

  static int _same(int s) => s;
}

TextSpan _t(String s) => TextSpan(text: s);
TextSpan _h(String s) => GuideBubble.highlight(s);

/// Ключі медової підказки «Обходи» - три базові характеристики обходу.
const kVisitKeys = ['visit_period', 'visit_left', 'visit_start'];

/// Група, яку створює урок «Групи показників» (мовою інтерфейсу).
String get kVisitsGroup => tr.lessonVisitsGroup;

/// Характеристика, яку урок «Групи показників» переносить в «Обходи»:
/// періодичність (дата обходу й дні до нього вже на плитках картки вулика -
/// у групі вони б повторились).
const kLessonVisitKey = 'visit_period';

// ---------------------------------------------------------------------------
// 1. Обходи
// ---------------------------------------------------------------------------

/// Кроки уроку «Групи показників» (номери - як сцени в ТЗ).
LessonCue? paramsLessonScript(LessonController c) {
  final param = c.data['param'] ?? tr.lessonParamFallback;
  switch (c.step) {
    case 1:
      return LessonCue(screen: 'map', highlight: const ['hive'], text: [
        _t(tr.lp1a),
        _h(tr.lp1b),
        _t('!'),
      ]);
    case 2:
      // панель можна гортати (на малому екрані «Параметри» нижче)
      return LessonCue(screen: 'map', highlight: const ['panel-params'], allow: const ['panel'], text: [
        _t(tr.lp2a),
        _h(tr.lp2b),
        _t('.'),
      ]);
    case 3:
      return LessonCue(screen: 'params', pic: LessonPic.blueprint, highlight: const ['param-create'], text: [
        _t(tr.lp3a),
        _h(tr.lp3b),
      ]);
    case 4:
      // етап 1 з 2: назва. «Далі» - лише коли назву вписано (інакше форма каже, чого бракує)
      return LessonCue(
        screen: 'param-form',
        pic: LessonPic.blueprint,
        highlight: const ['form-name'],
        // «Скасувати» закриває форму, урок повертається на «Створити параметр»;
        // «Далі» немає: назву вписано - «Готово» на клавіатурі чи вибір типу
        allow: const ['form-cancel', 'form-name'],
        // назва параметра - медовим, як назва кнопки
        // поле вводу - одна дія одним реченням
        text: [_t(tr.lpEnter), _h(tr.quoted(tr.lessonFramesParam)), _t('.')],
      );
    case 5:
      // тип значення - «Ціле число» (назву ще можна поправити); потім одиниці «шт»;
      // вписано - «Не забудь зберегти»
      final isInt = c.data['ptype'] == DataTypes.int_;
      if (!isInt) {
        return LessonCue(
          screen: 'param-form',
          pic: LessonPic.scheming,
          highlight: const ['form-type-int'],
          allow: const ['form-cancel', 'form-name'],
          text: [_t(tr.lpPickShort), _h(tr.quoted(DataTypes.label(DataTypes.int_))), _t('.')],
        );
      }
      return LessonCue(
        screen: 'param-form',
        pic: LessonPic.scheming,
        highlight: const ['form-unit'],
        allow: const ['form-cancel', 'form-name', 'form-type-int'],
        text: [_t(tr.lpEnter), _h(tr.lp5unitB), _t('.')],
      );
    case 6:
      return LessonCue(
        screen: 'param-form',
        pic: LessonPic.scheming,
        allowAll: true,
        highlight: const ['form-save'],
        text: [_t(tr.lp6a), _h(tr.lp6b), _t('!')],
      );
    case 7:
      return LessonCue(screen: 'params', pic: LessonPic.scheming, onContinue: () => c.go(8), text: [
        _t(tr.lp7a),
        _h(tr.quoted(param)),
        _t(tr.lp7b),
      ]);
    case 8:
      // нові параметри лежать у папці «Без групи» (кут екрана)
      return LessonCue(screen: 'params', pic: LessonPic.surprised, highlight: const ['loose-folder'], text: [
        _t(tr.lp8a),
        _h(tr.quoted(tr.lp8b)),
        _t('.'),
      ]);
    case 9:
      // характеристика обходу - у новій групі: у вікні «Без групи» узяти за ручку ⋮⋮
      return LessonCue(screen: 'params', pic: LessonPic.thinking, highlight: const ['lesson-visit-grip'], text: [
        _t(tr.lp10a),
        _h(tr.quoted(c.data['visit'] ?? tr.lessonVisitParam)),
        _t('.'),
      ]);
    case 10:
      // тягне: папки, «Нова група…» в ободку - відпустити на ній
      return LessonCue(screen: 'params', pic: LessonPic.thinking, allowAll: true, highlight: const ['drop-new'], text: [
        _t(tr.lpDragTo),
        _h(tr.quoted(tr.groupNewDots)),
        _t(tr.lpDragHold),
      ]);
    case 11:
      final named = (c.data['gname'] ?? '').toLowerCase() == kVisitsGroup.toLowerCase();
      return LessonCue(
        screen: 'group-form',
        pic: LessonPic.thinking,
        allowAll: true,
        // «Зберегти» в ободку - лише коли назва вже «Огляд» (інакше ободок - на полі)
        highlight: named ? const ['group-save'] : const ['group-field'],
        text: named
            ? [_t(tr.fillLessonSaveA), _h(tr.quoted(tr.save)), _t('.')]
            : [_t(tr.lpNameShort), _h(tr.quoted(kVisitsGroup)), _t('.')],
      );
    case 13:
      return LessonCue(
        screen: 'params',
        pic: LessonPic.thinking,
        highlight: const ['apply-scope'],
        onContinue: () => c.go(14),
        text: [
          _t(tr.lp11),
        ],
      );
    case 14:
      // список можна гортати (на малому екрані параметр уроку нижче)
      return LessonCue(
          screen: 'params',
          pic: LessonPic.thinking,
          highlight: const ['lesson-param-check'],
          allow: const ['list'],
          text: [
        _t(tr.lp12a),
        _h(tr.lp12b),
      ]);
    case 15:
      return LessonCue(screen: 'params', pic: LessonPic.thinking, highlight: const ['params-back'], text: [
        _t(tr.lp13a),
        _h(tr.lp13b),
      ]);
    case 16:
      return LessonCue(
        screen: 'map',
        pic: LessonPic.surprised,
        allow: const ['panel'],
        onDone: c.complete,
        text: [_t(tr.lp14)],
      );
  }
  return null;
}

int _paramsCheckpoint(int s) => switch (s) {
      <= 2 => 1,
      >= 3 && <= 6 => 3,
      >= 9 && <= 12 => 9,
      > 16 => 16,
      _ => s,
    };

/// «Назад» в уроці «Групи показників»: крок повертається разом із тим, що він
/// відкрив (вікно закривається) чи змінив у пісочниці (урок наново з того кроку).
LessonBackPlan? _paramsBack(int s) {
  const pop = LessonBackMode.popWindow,
      same = LessonBackMode.inPlace,
      re = LessonBackMode.relaunch,
      scr = LessonBackMode.screen;
  return switch (s) {
    2 => lessonBack(1, re), // панель вулика закрита
    3 => lessonBack(2, pop), // «Таблиця параметрів» закрита, панель відкрита
    4 => lessonBack(3, pop), // форма нового параметра закрита
    // форма сама скасовує дію кроку: назву (на 4), одиницю (на 5); тип - у межах кроку 5
    5 || 6 => lessonBack(s - 1, scr, fallback: 3),
    7 => lessonBack(6, scr, fallback: 3), // форма знову відкрита, параметр ще не збережений
    8 => lessonBack(7, same),
    9 => lessonBack(8, same), // вікно «Без групи» закривається (екран за кроком)
    10 => lessonBack(9, same), // тягнення скасовано - знову «Візьми за ⋮⋮»
    11 => lessonBack(9, pop), // вікно нової групи закрите (тягнення - одна дія: крок 10 лише поки тягнуть)
    13 => lessonBack(11, scr, fallback: 9), // вікно «Нова група» знову відкрите, група ще не збережена
    14 => lessonBack(13, same),
    15 => lessonBack(14, re), // параметр знову в картці
    16 => lessonBack(15, re), // знову «Таблиця параметрів»
    _ => null,
  };
}

/// Карта уроку 1: 3 вулики й 2 лежаки; зроблене до кроку - уже зроблено.
Future<Apiary> _paramsSetup(Repository repo, LessonController c) async {
  final aid = await repo.addApiary('Пасіка');
  final ts = await repo.listTemplates();
  final hiveT = ts.where((t) => t.name == 'Вулик').firstOrNull ?? ts.firstOrNull;
  final lezhak = ts.where((t) => t.name == 'Лежак').firstOrNull;
  if (hiveT != null) {
    for (final x in [0, 2, 4]) {
      await repo.placeTemplate(aid, hiveT.cells, x, 0, name: hiveT.name);
    }
  }
  if (lezhak != null) {
    for (final x in [0, 3]) {
      await repo.placeTemplate(aid, lezhak.cells, x, -2, name: lezhak.name);
    }
  }
  final els = await repo.listElements(aid);
  final hive = els.where((e) => e.isHive && e.label == '${hiveT?.name} 1').firstOrNull ??
      els.firstWhere((e) => e.isHive);
  c.data['hive'] = hive.id;
  final step = c.step;
  final name = c.data['param'];
  if (step >= 7 && name != null) {
    final pid = await repo.addParameter(name,
        unit: c.data['param_unit'], dataType: c.data['param_type'] ?? DataTypes.text);
    c.data['param_id'] = pid;
    if (step < 15) {
      final ids = await repo.attachedParameterIds(hive.entity, elType: 'hive');
      await repo.setAttachedParameters([...ids, pid], hive.entity);
    }
  }
  if (step >= 13) {
    // «Періодичність обходу» перенесена в нову групу «Огляд» (крок 11)
    final ids = <String>[];
    final id = await repo.baseParameterId('hive', kLessonVisitKey);
    if (id != null) ids.add(id);
    await repo.setParamGroups([ParamGroup(id: 'lesson-visits', name: kVisitsGroup, ids: ids)]);
  }
  return (await repo.getApiary(aid))!;
}

// ---------------------------------------------------------------------------
// 2. Шаблони
// ---------------------------------------------------------------------------

LessonCue? templatesLessonScript(LessonController c) {
  final tpl = c.data['template'] ?? tr.lessonTemplateFallback;
  switch (c.step) {
    case 1:
      return LessonCue(screen: 'map', onContinue: () => c.go(2), text: [
        _t(tr.lt1),
      ]);
    case 2:
      // меню вже відкрите (плашку торкнулись) - людина сама обирає «Шаблони»
      if (c.data['menu'] == '1') {
        return LessonCue(screen: 'map', highlight: const ['menu-templates'], allow: const ['menu-templates'], text: [
          _t(tr.lt2c),
          _h(tr.quoted(tr.templates)),
          _t('.'),
        ]);
      }
      // налаштування - у меню ☰: людина сама торкається плашки меню
      return LessonCue(screen: 'map', highlight: const ['map-menu'], allow: const ['map-menu'], text: [
        _t(tr.lt2a),
        _h(tr.settingsQuoted),
        _t(tr.lt2b),
      ]);
    case 3:
      return LessonCue(screen: 'settings', onContinue: () => c.go(4), text: [
        _t(tr.lt3a),
        _h(tr.quoted(tr.templates)),
        _t(tr.lt3b),
      ]);
    case 4:
      return LessonCue(screen: 'settings', pic: LessonPic.blueprint, highlight: const ['template-create'], text: [
        _t(tr.lt4a),
        _h(tr.templateCreateQuoted),
      ]);
    case 5:
      return LessonCue(screen: 'editor', pic: LessonPic.blueprint, highlight: const ['editor-add'], text: [
        _t(tr.lt5),
        _h('«+»'),
      ]);
    case 6:
      return LessonCue(
          screen: 'editor-picker',
          pic: LessonPic.scheming,
          highlight: const ['picker-pages'],
          allow: const ['picker-tabs'],
          text: [
            _t(tr.lt6a),
            _h(tr.lt6b),
          ]);
    case 7:
      return LessonCue(
          screen: 'editor-picker',
          pic: LessonPic.scheming,
          highlight: const ['picker-obstacle'],
          allow: const ['picker-tabs'],
          text: [
        _t(tr.lt7a),
        _h(tr.lt7b),
      ]);
    case 8:
      return LessonCue(screen: 'editor', pic: LessonPic.scheming, allow: const ['grid'], text: [
        _t(tr.lt8a),
        GuideBubble.task(tr.lt8b),
        _t(tr.lt8c),
      ]);
    case 9:
      return LessonCue(screen: 'editor', pic: LessonPic.scheming, highlight: const ['square'], text: [
        _t(tr.lt9a),
        GuideBubble.task(tr.lt9b),
        _t(tr.lt9c),
      ]);
    case 10:
      return LessonCue(screen: 'editor', pic: LessonPic.blueprint, highlight: const ['editor-add'], text: [
        _t(tr.lt10a),
        _h(tr.lt10b),
      ]);
    case 11:
      return LessonCue(screen: 'editor', pic: LessonPic.blueprint, highlight: const ['editor-move'], text: [
        _t(tr.lt11a),
        _h(tr.lt11b),
      ]);
    case 12:
      return LessonCue(screen: 'editor', pic: LessonPic.thinking, allow: const ['grid'], text: [
        _t(tr.lt12a),
        GuideBubble.task(tr.lt12b),
      ]);
    case 13:
      return LessonCue(screen: 'editor', pic: LessonPic.blueprint, highlight: const ['editor-save'], text: [
        _t(tr.lt13a),
        _h(tr.lt13b),
        _t(tr.lt13c),
      ]);
    case 14:
      return LessonCue(
        screen: 'template-name',
        pic: LessonPic.blueprint,
        allowAll: true,
        deny: const ['name-cancel'],
        highlight: const ['name-save'],
        text: [_t(tr.lt14a), _h(tr.lt13b), _t(tr.lt14b)],
      );
    case 15:
      return LessonCue(screen: 'settings', onDone: c.complete, text: [
        _t(tr.lt15a),
        _h(tr.quoted(tpl)),
        _t(tr.lt15b),
      ]);
  }
  return null;
}

/// «Назад» в уроці «Шаблони»: вікна закриваються, редактор сам повертає свої
/// плитки (знімок на початку кроку), збережений шаблон знову в редакторі.
LessonBackPlan? _templatesBack(int s) {
  const pop = LessonBackMode.popWindow, same = LessonBackMode.inPlace, scr = LessonBackMode.screen;
  return switch (s) {
    2 || 4 => lessonBack(s - 1, same),
    3 => lessonBack(2, pop), // «Налаштування» закриті
    5 => lessonBack(4, pop), // редактор закритий
    6 => lessonBack(5, pop), // вікно вибору плиток закрите
    7 => lessonBack(6, scr, fallback: 5), // вікно гортається назад до вуликів
    >= 8 && <= 13 => lessonBack(s - 1, scr, fallback: 5),
    14 => lessonBack(13, pop), // вікно назви закрите
    15 => lessonBack(14, scr, fallback: 5), // вікно назви знову відкрите, шаблон ще не збережений
    _ => null,
  };
}

int _templatesCheckpoint(int s) => switch (s) {
      < 1 => 1,
      >= 5 && <= 14 => 5,
      > 15 => 15,
      _ => s,
    };

/// Перешкода «2×2», як у шаблоні з уроку (для відновлення після кроку 15).
Map<String, dynamic> lessonSquareCells() => {
      for (final k in ['0,0', '1,0', '0,1', '1,1'])
        k: const CellValue(type: 'obstacle', variant: 'mountain').toJson(),
    };

Future<Apiary> _templatesSetup(Repository repo, LessonController c) async {
  final aid = await repo.addApiary('Пасіка');
  final name = c.data['template'];
  if (c.step >= 15 && name != null) await repo.addTemplate(name, 2, 2, lessonSquareCells());
  return (await repo.getApiary(aid))!;
}

// ---------------------------------------------------------------------------

/// Уроки в плитках «Навчання» (після «Базових понять»).
List<LessonDef> get kLessons => [
  LessonDef(
    id: 'params',
    title: tr.lessonParamsTitle,
    image: 'assets/guide/beekeeper_thinking.webp',
    script: paramsLessonScript,
    setup: _paramsSetup,
    checkpoint: _paramsCheckpoint,
    steps: 16,
    back: _paramsBack,
  ),
  LessonDef(
    id: 'templates',
    title: tr.templates,
    image: 'assets/guide/beekeeper_blueprint.webp',
    script: templatesLessonScript,
    setup: _templatesSetup,
    checkpoint: _templatesCheckpoint,
    steps: 15,
    back: _templatesBack,
  ),
  // QR-код, Склад, Фінанси - уроки-екскурсії (guided_lessons.dart)
];
