import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../tutorial/lesson_list.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../logic/hive_objects.dart';
import '../logic/merge_layout.dart';
import '../services/qr_labels.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/lesson_help_button.dart';
import '../ui/grid_view.dart';
import '../ui/theme.dart';
import '../l10n/l10n.dart';

/// Назва вулика для наліпки. Вулики однієї групи мають спільну назву, тож
/// до неї додається порядковий номер вулика-об'єкта в групі (зверху вниз,
/// зліва направо). Злиті клітинки одного вулика — один номер.
String hiveLabelName(MapElement el, List<MapElement> all) {
  final base = (el.label != null && el.label!.isNotEmpty) ? el.label! : tr.hive;
  if (el.groupId == null) return base;
  final objs = hiveObjects([for (final e in all) if (e.groupId == el.groupId) e]);
  if (objs.length < 2) return base;
  return '$base · ${objs.indexWhere((o) => o.any((e) => e.id == el.id)) + 1}';
}

/// Порівняння рядків із числами «по-людськи»: «Вулик 2» < «Вулик 10».
int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a.toLowerCase()).toList();
  final pb = re.allMatches(b.toLowerCase()).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final x = pa[i], y = pb[i];
    final c = x.group(1) != null && y.group(1) != null
        ? BigInt.parse(x.group(1)!).compareTo(BigInt.parse(y.group(1)!))
        : x.group(0)!.compareTo(y.group(0)!);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// "Генерувати QR-коди": карта пасіки, де вулики з кодом мають зелений
/// ободок. Тап обирає/знімає вулики (кілька; вулик на кілька клітинок —
/// цілком), "Згенерувати" створює НОВИЙ код для кожного обраного (старий
/// код вулика, якщо був, вимикається) і показує наліпки.
class QrGenerateScreen extends StatefulWidget {
  final Repository repo;
  final Apiary apiary;
  const QrGenerateScreen({super.key, required this.repo, required this.apiary});
  @override
  State<QrGenerateScreen> createState() => _QrGenerateScreenState();
}

class _QrGenerateScreenState extends State<QrGenerateScreen> {
  final grid = GridController(cellSize: 34, minCell: 14, maxCell: 56);
  List<MapElement> elements = [];

  /// Вулики-об'єкти (злиті клітинки одного вулика — один об'єкт).
  List<List<MapElement>> objects = [];

  /// Id головних клітинок об'єктів, що вже мають код.
  Set<String> linked = {};

  /// Id головних клітинок обраних об'єктів.
  final Set<String> selected = {};

  Set<String> _members(Set<String> heads) => {
        for (final o in objects)
          if (heads.contains(o.first.id)) ...o.map((e) => e.id)
      };
  bool _busy = false;

  List<SceneCell>? _cells;

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
    _init();
  }

  bool _inLesson = false;

  /// Урок: пісочниця й вибір перед «Згенерувати» - «Назад» прибирає коди, і вулики знову обрані.
  Map<String, List<Map<String, Object?>>>? _before;
  Set<String> _chosenBefore = {};

  Future<bool> _lessonBack(String key) async {
    final b = _before;
    if (!mounted || key != 'qr-generate' || b == null) return false;
    await widget.repo.restoreAll(b);
    if (!mounted) return false;
    setState(() {
      selected
        ..clear()
        ..addAll(_chosenBefore);
      _cells = null;
      _busy = false;
    });
    await _reload();
    return false; // екран наліпок закриє сам урок
  }

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    grid.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _reload();
    // одразу обрано всі вулики без коду — найчастіший випадок
    if (mounted && selected.isEmpty) _selectAllWithout();
    if (elements.isNotEmpty) {
      var minX = elements.first.x, maxX = minX, minY = elements.first.y, maxY = minY;
      for (final e in elements) {
        if (e.x < minX) minX = e.x;
        if (e.x > maxX) maxX = e.x;
        if (e.y < minY) minY = e.y;
        if (e.y > maxY) maxY = e.y;
      }
      grid.centerOnGrid((minX + maxX + 1) / 2, (minY + maxY + 1) / 2);
    }
  }

  Future<void> _reload() async {
    final els = await widget.repo.listElements(widget.apiary.id);
    final l = await widget.repo.elementIdsWithQr(widget.apiary.id);
    if (!mounted) return;
    final objs = hiveObjects(els);
    setState(() {
      elements = els;
      objects = objs;
      linked = {
        for (final o in objs)
          if (o.any((e) => l.contains(e.id))) o.first.id
      };
      selected.removeWhere((id) => !objs.any((o) => o.first.id == id));
      _cells = null;
    });
  }

  List<SceneCell> _scene() => _cells ??= buildScene<String>(
        items: [
          for (final e in elements)
            MergeItem<String>(
              e.id,
              e.x,
              e.y,
              mergeKeyOf(e),
            )
        ],
        look: {
          for (final e in elements) e.id: (type: e.type, variant: e.variant, icon: e.icon, color: e.color)
        },
        selected: _members(selected),
        outlined: _members(linked),
        outlineColor: const Color(0xFF1E5E2E), // код уже є - темно-зелений
      );

  void _onTap(GridPress p) {
    if (_busy) return;
    final el = elements.where((e) => e.x == p.cell.$1 && e.y == p.cell.$2).firstOrNull;
    if (el == null || !el.isHive) return; // коди — лише для вуликів
    final head = objects.firstWhere((o) => o.any((e) => e.id == el.id), orElse: () => [el]).first;
    setState(() {
      if (!selected.remove(head.id)) selected.add(head.id);
      _cells = null;
    });
  }

  void _selectAllWithout() {
    setState(() {
      selected
        ..clear()
        ..addAll([for (final o in objects) if (!linked.contains(o.first.id)) o.first.id]);
      _cells = null;
    });
  }

  Future<void> _generate() async {
    if (_busy || selected.isEmpty) return;
    final replacing = selected.where(linked.contains).length;
    if (replacing > 0) {
      final ok = await showConfirm(context,
          title: tr.qrRegenTitle,
          text: tr.qrRegenText(replacing, selected.length),
          confirmText: tr.qrRegen);
      if (!ok || !mounted || _busy) return;
    }
    setState(() => _busy = true);
    try {
      // номери кодів ідуть за назвами вуликів («Вулик 2» раніше за «Вулик 10»),
      // щоб № на наліпці зростав разом із назвою; без назви — порядок на карті
      // (objects уже впорядковані зверху вниз, зліва направо)
      final chosen = [for (final o in objects) if (selected.contains(o.first.id)) o];
      final order = {for (var i = 0; i < chosen.length; i++) chosen[i].first.id: i};
      chosen.sort((a, b) {
        final c = naturalCompare(
            hiveLabelName(a.first, elements), hiveLabelName(b.first, elements));
        return c != 0 ? c : order[a.first.id]!.compareTo(order[b.first.id]!);
      });
      if (_inLesson) {
        _before = await widget.repo.dumpAll();
        _chosenBefore = {...selected};
      }
      final codes = await widget.repo.generateQrForObjects(chosen);
      final byId = {for (final o in chosen) o.first.id: o.first};
      final labels = [
        for (final c in codes)
          QrLabel(code: c.code, name: hiveLabelName(byId[c.elementId]!, elements), number: c.number)
      ];
      if (!mounted) return;
      setState(() {
        selected.clear();
        _cells = null;
      });
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => QrLabelsScreen(labels: labels, apiaryName: widget.apiary.name),
      ));
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hives = objects.length;
    final withCode = objects.where((o) => linked.contains(o.first.id)).length;
    return Scaffold(
      body: SafeArea(
        child: ScreenColumn(children: [
          TopBar(
              title: tr.qrCodesOf(widget.apiary.name),
              onBack: () => Navigator.pop(context),
              help: LessonHelpButton(repo: widget.repo, place: LessonPlace.qr)),
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: InfiniteGrid(
                  controller: grid,
                  cells: _scene(),
                  maskSelected: false,
                  showMoveHints: false, // тут нічого не переміщується
                  selectColor: AppColors.danger, // обрано (коду немає) - червоний ободок
                  selectWidth: 5,
                  onTap: _onTap,
                ),
              ),
              const Positioned.fill(child: ScreenFrame()),
              Positioned(
                top: 10,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: TourTarget('qr-legend', child: CapsuleLabel(
                      elements.isEmpty
                          ? tr.qrNoHives
                          : tr.qrLegend(withCode, hives),
                    )),
                  ),
                ),
              ),
              // масштаб - як на основній карті: праворуч по центру
              Positioned(
                right: 14,
                top: 0,
                bottom: 0,
                child: Center(child: ZoomButtons(controller: grid)),
              ),
            ]),
          ),
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: PillButton(
                  text: tr.qrAllWithoutCode,
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  height: 46,
                  fontSize: 13,
                  onPressed: _busy || hives == withCode ? null : _selectAllWithout,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TourTarget('qr-generate', child: PillButton(
                  text: _busy ? tr.qrCreating : tr.qrGenerateN(selected.length),
                  bg: AppColors.accent,
                  height: 46,
                  fontSize: 14,
                  onPressed: _busy || selected.isEmpty ? null : _generate,
                )),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Готові наліпки: перегляд і збереження PDF для друку.
class QrLabelsScreen extends StatefulWidget {
  final List<QrLabel> labels;
  final String apiaryName;
  const QrLabelsScreen({super.key, required this.labels, required this.apiaryName});
  @override
  State<QrLabelsScreen> createState() => _QrLabelsScreenState();
}

class _QrLabelsScreenState extends State<QrLabelsScreen> {
  List<Uint8List>? _pngs;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _render();
  }

  Future<void> _render() async {
    final out = <Uint8List>[];
    for (final l in widget.labels) {
      out.add(await renderLabelPng(l));
    }
    if (mounted) setState(() => _pngs = out);
  }

  /// «Друк»: системне вікно друку телефона/комп'ютера, без збереження файлу.
  Future<void> _print() async {
    final pngs = _pngs;
    if (pngs == null || _saving) return;
    setState(() => _saving = true);
    try {
      final bytes = await buildLabelsPdf(pngs);
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: _fileName());
    } catch (e) {
      if (mounted) await showInfo(context, tr.printFailed('$e'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _fileName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final safe = widget.apiaryName
        .replaceAll(RegExp(r'[^\p{L}\p{N}_-]+', unicode: true), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return 'qr_${safe.isEmpty ? 'pasika' : safe}_'
        '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.pdf';
  }

  Future<void> _savePdf() async {
    final pngs = _pngs;
    if (pngs == null || _saving) return;
    setState(() => _saving = true);
    try {
      final bytes = await buildLabelsPdf(pngs);
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final safe = widget.apiaryName
          .replaceAll(RegExp(r'[^\p{L}\p{N}_-]+', unicode: true), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final name = 'qr_${safe.isEmpty ? 'pasika' : safe}_'
          '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.pdf';
      final msg = await saveLabelsPdf(bytes, name);
      if (mounted) await showInfo(context, msg);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pngs = _pngs;
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
                title: tr.qrLabelsN(widget.labels.length), onBack: () => Navigator.pop(context)),
            Expanded(
              child: pngs == null
                  ? const Center(child: CircularProgressIndicator())
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 180,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: kLabelW / kLabelH,
                      ),
                      itemCount: pngs.length,
                      itemBuilder: (_, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(pngs[i], fit: BoxFit.contain, gaplessPlayback: true),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: TourTarget('qr-print', child: PillButton(
                    text: tr.print,
                    bg: AppColors.accent,
                    height: 48,
                    radius: 16,
                    onPressed: pngs == null || _saving ? null : _print,
                  )),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PillButton(
                    text: _saving ? tr.pleaseWait : tr.savePdf,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    height: 48,
                    radius: 16,
                    onPressed: pngs == null || _saving ? null : _savePdf,
                  ),
                ),
              ]),
            ),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
