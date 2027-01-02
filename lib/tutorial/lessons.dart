import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/cell_value.dart';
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

// ---------------------------------------------------------------------------
// 1. Обходи
// ---------------------------------------------------------------------------

/// Кроки уроку «Що записувати»: відкрити вулик → список → свій показник (назва, тип, одиниця, «Зберегти») →
/// вимкнути зайвий → назад до картки.
LessonCue? paramsLessonScript(LessonController c) {
  switch (c.step) {
    case 1:
      return LessonCue(screen: 'map', highlight: const ['hive'], text: [_t(tr.lp1)]);
    case 2:
      // картку можна гортати (на малому екрані кнопка нижче)
      return LessonCue(screen: 'map', highlight: const ['panel-params'], allow: const ['panel'], text: [
        _t(tr.lp2(tr.panelAddParams)),
      ]);
    case 3:
      return LessonCue(
          screen: 'params', pic: LessonPic.blueprint, highlight: const ['param-create'], text: [_t(tr.lp3)]);
    case 4:
      return LessonCue(
        screen: 'param-form',
        pic: LessonPic.blueprint,
        highlight: const ['form-name'],
        // «Скасувати» закриває форму, урок повертається на «+»; назву вписано - крок іде далі сам
        allow: const ['form-cancel', 'form-name'],
        text: [_t('${tr.lpEnter}${tr.quoted(tr.lessonFramesParam)}${tr.lpIntoName}')],
      );
    case 5:
      // тип значення - «Ціле число»; потім одиниця «шт»
      final isInt = c.data['ptype'] == DataTypes.int_;
      if (!isInt) {
        return LessonCue(
          screen: 'param-form',
          pic: LessonPic.scheming,
          highlight: const ['form-type-int'],
          allow: const ['form-cancel', 'form-name'],
          text: [_t('${tr.lpPickShort}${tr.quoted(DataTypes.label(DataTypes.int_))}.')],
        );
      }
      return LessonCue(
        screen: 'param-form',
        pic: LessonPic.scheming,
        highlight: const ['form-unit'],
        allow: const ['form-cancel', 'form-name', 'form-type-int'],
        text: [_t('${tr.lpEnter}${tr.lp5unitB}${tr.lpIntoUnit}')],
      );
    case 6:
      return LessonCue(
        screen: 'param-form',
        pic: LessonPic.scheming,
        allowAll: true,
        highlight: const ['form-save'],
        text: [_t(tr.lessonTapIt(tr.save))],
      );
    case 7:
      // список можна гортати (на малому екрані показник уроку нижче)
      return LessonCue(
          screen: 'params',
          pic: LessonPic.thinking,
          highlight: const ['lesson-param-check'],
          allow: const ['list'],
          text: [_t(tr.lp7(tr.lessonExtraParam))]);
    case 8:
      return LessonCue(
          screen: 'params', pic: LessonPic.thinking, highlight: const ['params-back'], text: [_t(tr.lp8)]);
    case 9:
      return LessonCue(
        screen: 'map',
        pic: LessonPic.surprised,
        // новий показник - плиткою в ободку; картку видно всю, без затемнення
        allowAll: true,
        highlight: const ['panel-own'],
        onDone: c.complete,
        text: [_t(tr.lp9)],
      );
  }
  return null;
}

int _paramsCheckpoint(int s) => switch (s) {
      <= 2 => 1,
      >= 3 && <= 6 => 3,
      > 9 => 9,
      _ => s,
    };

/// «Назад» в уроці «Що записувати»: крок повертається разом із тим, що він
/// відкрив (вікно закривається) чи змінив у пісочниці (урок наново з того кроку).
LessonBackPlan? _paramsBack(int s) {
  const pop = LessonBackMode.popWindow, re = LessonBackMode.relaunch, scr = LessonBackMode.screen;
  return switch (s) {
    2 => lessonBack(1, re), // панель вулика закрита
    3 => lessonBack(2, pop), // список закрито, картка відкрита
    4 => lessonBack(3, pop), // форма нового показника закрита
    // форма сама скасовує дію кроку: назву (на 4), одиницю (на 5); тип - у межах кроку 5
    5 || 6 => lessonBack(s - 1, scr, fallback: 3),
    7 => lessonBack(6, scr, fallback: 3), // форма знову відкрита, показник ще не збережений
    8 => lessonBack(7, re), // зайвий знову увімкнений
    9 => lessonBack(8, re), // знову список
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
  // «зайвий» показник уроку: уже був до нас, на кроці 7 його вимикають. До вулика його додає
  // сам екран показників - на картці вулика на початку уроку його ще не видно
  c.data['extra_id'] =
      await repo.addParameter(tr.lessonExtraParam, unit: tr.lessonExtraUnit, dataType: DataTypes.int_);
  if (step >= 7 && name != null) {
    final pid = await repo.addParameter(name,
        unit: c.data['param_unit'], dataType: c.data['param_type'] ?? DataTypes.text);
    c.data['param_id'] = pid;
    final ids = await repo.attachedParameterIds(hive.entity, elType: 'hive');
    await repo.setAttachedParameters([...ids, pid], hive.entity);
  }
  return (await repo.getApiary(aid))!;
}

// ---------------------------------------------------------------------------
// 2. Шаблони
// ---------------------------------------------------------------------------

LessonCue? templatesLessonScript(LessonController c) {
  switch (c.step) {
    case 1:
      // меню вже відкрите (плашку торкнулись) - людина сама обирає «Шаблони»
      if (c.data['menu'] == '1') {
        return LessonCue(
            screen: 'map',
            highlight: const ['menu-templates'],
            allow: const ['menu-templates'],
            text: [_t('${tr.lpPickShort}${tr.quoted(tr.templates)}.')]);
      }
      return LessonCue(
          screen: 'map', highlight: const ['map-menu'], allow: const ['map-menu'], text: [_t(tr.lt1)]);
    case 2:
      return LessonCue(
          screen: 'settings', pic: LessonPic.blueprint, highlight: const ['template-create'], text: [_t(tr.lt2)]);
    case 3:
      return LessonCue(
          screen: 'editor', pic: LessonPic.blueprint, highlight: const ['editor-add'], text: [_t(tr.lt3)]);
    case 4:
      return LessonCue(
          screen: 'editor-picker',
          pic: LessonPic.scheming,
          highlight: const ['picker-pages'],
          allow: const ['picker-tabs'],
          text: [_t(tr.lt4)]);
    case 5:
      return LessonCue(
          screen: 'editor-picker',
          pic: LessonPic.scheming,
          highlight: const ['picker-obstacle'],
          allow: const ['picker-tabs'],
          text: [_t(tr.lt5)]);
    case 6:
      return LessonCue(screen: 'editor', pic: LessonPic.scheming, allow: const ['grid'], text: [_t(tr.lt6)]);
    case 7:
      return LessonCue(
          screen: 'editor', pic: LessonPic.scheming, highlight: const ['square'], text: [_t(tr.lt7)]);
    case 8:
      return LessonCue(
          screen: 'editor', pic: LessonPic.blueprint, highlight: const ['editor-save'], text: [_t(tr.lt8)]);
    case 9:
      return LessonCue(
        screen: 'template-name',
        pic: LessonPic.blueprint,
        allowAll: true,
        deny: const ['name-cancel'],
        highlight: const ['name-save'],
        text: [_t(tr.lt9)],
      );
    case 10:
      return LessonCue(screen: 'settings', onDone: c.complete, text: [_t(tr.lt10)]);
  }
  return null;
}

/// «Назад» в уроці «Шаблони»: вікна закриваються, редактор сам повертає свої
/// плитки (знімок на початку кроку), збережений шаблон знову в редакторі.
LessonBackPlan? _templatesBack(int s) {
  const pop = LessonBackMode.popWindow, scr = LessonBackMode.screen;
  return switch (s) {
    2 => lessonBack(1, pop), // «Налаштування» закриті
    3 => lessonBack(2, pop), // редактор закритий
    4 => lessonBack(3, pop), // вікно вибору плиток закрите
    5 => lessonBack(4, scr, fallback: 3), // вікно гортається назад до вуликів
    >= 6 && <= 8 => lessonBack(s - 1, scr, fallback: 3),
    9 => lessonBack(8, pop), // вікно назви закрите
    10 => lessonBack(9, scr, fallback: 3), // вікно назви знову відкрите, шаблон ще не збережений
    _ => null,
  };
}

int _templatesCheckpoint(int s) => switch (s) {
      < 1 => 1,
      >= 3 && <= 9 => 3,
      > 10 => 10,
      _ => s,
    };

/// Перешкода «2×2», як у шаблоні з уроку (для відновлення на кроці 10).
Map<String, dynamic> lessonSquareCells() => {
      for (final k in ['0,0', '1,0', '0,1', '1,1'])
        k: const CellValue(type: 'obstacle', variant: 'mountain').toJson(),
    };

Future<Apiary> _templatesSetup(Repository repo, LessonController c) async {
  final aid = await repo.addApiary('Пасіка');
  final name = c.data['template'];
  if (c.step >= 10 && name != null) await repo.addTemplate(name, 2, 2, lessonSquareCells());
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
    steps: 9,
    back: _paramsBack,
  ),
  LessonDef(
    id: 'templates',
    title: tr.templates,
    image: 'assets/guide/beekeeper_blueprint.webp',
    script: templatesLessonScript,
    setup: _templatesSetup,
    checkpoint: _templatesCheckpoint,
    steps: 10,
    back: _templatesBack,
  ),
  // QR-код, Склад, Фінанси - уроки-екскурсії (guided_lessons.dart)
];
