import 'dart:async';
import 'dart:io' show Directory, File;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show HapticFeedback, SystemSound, SystemSoundType;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/repository.dart';
import '../logic/modules.dart';
import '../logic/receipt_detect.dart';
import '../services/receipt_ocr.dart';
import '../services/photo_pick.dart';
import '../ui/app_drawer.dart';
import '../ui/common.dart';
import '../ui/theme.dart';
import '../data/finance.dart';
import 'fin_add_screen.dart';
import '../l10n/l10n.dart';

/// Чи є на цьому пристрої камера-сканер (телефон/планшет).
bool get qrCameraAvailable => photoCameraAvailable;

/// Фото чека для нової витрати: на телефоні - камера з рамкою-контуром (як у
/// сканері), на комп'ютері - звичайний вибір файла. null - скасовано або угорі
/// перемкнули на «Код вулика» й зчитали код: тоді тут же відкривається цей вулик.
Future<String?> shootReceipt(BuildContext context, Repository repo, {required bool camera}) async {
  if (!camera || !qrCameraAvailable) return pickReceiptPhoto(camera: camera);
  final nav = Navigator.of(context);
  String? hive;
  final path = await nav.push<String>(MaterialPageRoute(
      builder: (_) => QrScanScreen(receiptPick: true, onHiveCode: (code) => hive = code)));
  if (hive != null && nav.mounted) await AppDrawer.openHiveByCode(nav, repo, hive!);
  return path;
}

/// Отримати текст QR-коду: на телефоні — камерою, на комп'ютері (де
/// сканера немає) — ручним вводом. null — скасовано.
///
/// З [receiptRepo] у сканері є ще й режим «Чек»: фото чека розпізнається й
/// потрапляє у таблицю нової витрати у фінансах (рядки «на склад» стають приходом).
Future<String?> scanQrCode(BuildContext context,
    {String? title, String? skipLabel, Repository? receiptRepo}) async {
  if (!qrCameraAvailable) return _manualEntry(context);
  return Navigator.of(context).push<String>(MaterialPageRoute(
    builder: (_) => QrScanScreen(title: title, skipLabel: skipLabel, receiptRepo: receiptRepo),
  ));
}

/// Повертається замість коду, коли натиснули [skipLabel] («Пропустити цей вулик»).
const kQrSkip = '\u0000skip';

/// Вулик (об'єкт), для якого прив'язують наліпку.
class QrBindTarget {
  final String id;
  final String name;
  const QrBindTarget(this.id, this.name);
}

/// Чим закінчилась спроба прив'язати відсканований код.
enum QrBindResult { linked, rejected }

/// «Прив'язати підряд»: сканер лишається відкритим, поки пасічник іде по
/// вуликах; кожен код [bind] записується одразу (закрили - нічого не втрачено).
class QrBindConfig {
  /// Вулики в порядку обходу.
  final List<QrBindTarget> targets;
  final Future<QrBindResult> Function(QrBindTarget target, String code) bind;
  const QrBindConfig({required this.targets, required this.bind});
}

/// Підсумок сеансу «Прив'язати підряд».
class QrBindSummary {
  final Set<String> linked;
  final Set<String> skipped;
  const QrBindSummary(this.linked, this.skipped);
}

Future<String?> _manualEntry(BuildContext context) async {
  final v = await showTextPrompt(context, title: tr.qrManual, initial: '');
  final t = v?.trim() ?? '';
  return t.isEmpty ? null : t;
}

/// Повноекранна камера: код вулика й чек (перемикач угорі). QR-код: з'являється
/// рамка, тримайте телефон нерухомо [qrHold], і код зчитується. Чек: обводиться
/// його контур, знімає кнопка «Зняти»; готове фото чека - кнопкою «З галереї».
class QrScanScreen extends StatefulWidget {
final String? title;

  /// Додаткова кнопка «пропустити» (наприклад, при прив'язці наліпок підряд).
  final String? skipLabel;

  /// Склад, куди потрапляє чек: якщо задано - камера шукає ще й чек і
  /// передає його у таблицю нової витрати у фінансах.
  final Repository? receiptRepo;

  /// Прив'язка наліпок підряд (сканер не закривається після кожного коду).
  final QrBindConfig? bind;

  /// Відкрито з «Фінансів»: екран одразу в режимі «Чек»; знімок повертається
  /// шляхом до файлу, а таблицю витрати не відкриває (її вже відкрито).
  final bool receiptPick;

  /// Для [receiptPick]: код вулика (угорі перемкнули на «Код вулика») віддається сюди,
  /// а не результатом екрана - інакше його сприйняли б за шлях до фото чека.
  final void Function(String code)? onHiveCode;
  const QrScanScreen(
      {super.key,
      this.title,
      this.skipLabel,
      this.receiptRepo,
      this.bind,
      this.receiptPick = false,
      this.onHiveCode});

  /// Тест: вибір фото з галереї без системного вікна.
  @visibleForTesting
  static Future<String?> Function()? debugGallery;

  /// Скільки тримати камеру над QR-кодом.
  static const qrHold = Duration(milliseconds: 1500);

  /// Скільки показувати зроблений знімок чека (фіксація), перш ніж іти далі.
  static const receiptHold = Duration(milliseconds: 1500);

  /// «Зняти»: відлік 2-1 по півтори секунди сумарно (було 3-2-1 - довго).
  static const shootCountdown = Duration(milliseconds: 750);

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _ctrl = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.unrestricted,
  );
  final _previewKey = GlobalKey();
  Timer? _timer;
  int _ticks = 0;

  // камера видає той самий код багато разів на секунду - повертаємо лише
  // перший, інакше pop викликався б кілька разів і закрив зайві екрани
  bool _done = false;

  // поки відкрите вікно ручного вводу чи системна камера, кадри не слухаємо
  bool _manualOpen = false;

  // QR: який код бачимо, відколи й коли востаннє
  String? _qr;
  DateTime? _qrSince;
  DateTime _qrSeen = DateTime.fromMillisecondsSinceEpoch(0);

  // прив'язка підряд: поточний вулик, що зроблено, що пропущено
  int _bi = 0;
  final Set<String> _bLinked = {};
  final Set<String> _bSkipped = {};
  bool _bBusy = false;
  String? _bToast;
  Timer? _toastTimer;

  // щойно прив'язаний код не читаємо знову, поки наліпку не прибрали з кадру
  String? _ignoreCode;
  DateTime _anySeen = DateTime.fromMillisecondsSinceEpoch(0);

  // чек: контур у кадрі, відколи він стоїть на місці
  ReceiptQuad? _quad;
  int _quadMisses = 0;
  bool _analysing = false;
  bool _capturing = false;

  /// Зроблений знімок чека: показується на екрані [QrScanScreen.receiptHold].
  Uint8List? _frozen;

  // відлік 3-2-1 після «Зняти»: кнопки сховані, чек треба тримати нерухомо
  int? _countdown;
  Timer? _cdTimer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 150), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _toastTimer?.cancel();
    _cdTimer?.cancel();
    unawaited(_ctrl.dispose());
    super.dispose();
  }

  bool get _receiptOn => widget.receiptRepo != null || widget.receiptPick;

  /// Перемикач «Код вулика / Чек» угорі - однаковий, звідки б не відкрили; немає його
  /// лише там, де один із модулів (QR-код чи Фінанси) вимкнено.
  bool get _switchOn =>
      (widget.receiptRepo != null || (widget.receiptPick && widget.onHiveCode != null)) &&
      Modules.has(AppModule.qr) &&
      Modules.has(AppModule.fin);

  /// Код вулика прочитано (камерою чи вписано) - закрити сканер.
  void _popCode(String code) {
    _done = true;
    if (widget.receiptPick) {
      widget.onHiveCode?.call(code);
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(code);
  }

  /// Режим «Чек» (перемикач угорі): камера шукає контур чека, а не QR-код.
  late bool _receipt = widget.receiptPick;

  void _setMode(bool receipt) {
    if (_receipt == receipt) return;
    setState(() {
      _receipt = receipt;
      _qr = null;
      _qrSince = null;
      _quad = null;
      _quadMisses = 0;
    });
  }

  Widget _modeSwitch() {
    Widget tab(String text, bool receipt) => Expanded(
          child: PillButton(
            text: text,
            bg: _receipt == receipt ? AppColors.accent : AppColors.darkBtn,
            fg: _receipt == receipt ? Colors.white : AppColors.text,
            height: 40,
            fontSize: 13,
            onPressed: () => _setMode(receipt),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(children: [tab(tr.qrTabHive, false), const SizedBox(width: 8), tab(tr.qrTabReceipt, true)]),
    );
  }

  /// Частка (0..1) витриманого часу над QR-кодом або над чеком.
  double get _progress {
    final now = DateTime.now();
    if (_qr != null && _qrSince != null) {
      return (now.difference(_qrSince!).inMilliseconds / QrScanScreen.qrHold.inMilliseconds)
          .clamp(0.0, 1.0);
    }
    return 0;
  }

  void _tick() {
    if (!mounted || _done) return;
    _ticks++;
    final now = DateTime.now();
    // код зник із кадру більш ніж на 0,7 с - відлік спочатку
    if (_qr != null && now.difference(_qrSeen).inMilliseconds > 700) {
      _qr = null;
      _qrSince = null;
    }
    if (_ignoreCode != null && now.difference(_anySeen).inMilliseconds > 1000) _ignoreCode = null;
    if (widget.bind != null) {
      if (_qr != null && _qrSince != null && !_bBusy && now.difference(_qrSince!) >= QrScanScreen.qrHold) {
        unawaited(_bindCurrent(_qr!));
      }
      setState(() {});
      return;
    }
    if (_qr != null && _qrSince != null && now.difference(_qrSince!) >= QrScanScreen.qrHold) {
      HapticFeedback.mediumImpact();
      _popCode(_qr!);
      return;
    }
    if (_receiptOn && _receipt && !_manualOpen && !_capturing && _ticks % 3 == 0) {
      unawaited(_analyse());
    }
    setState(() {});
  }

  /// Знімок того, що видно на екрані (зменшений) -> чи є там чек.
  Future<void> _analyse() async {
    if (_analysing) return;
    _analysing = true;
    try {
      final ro = _previewKey.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary || ro.size.width <= 0) return;
      final img = await ro.toImage(pixelRatio: 120 / ro.size.width);
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width, h = img.height;
      img.dispose();
      if (data == null || !mounted || _done || !_receipt) return;
      final q = detectReceipt(data.buffer.asUint8List(), w, h);
      if (q == null) {
        // один пропущений кадр не скидає відлік (рука трохи тремтить)
        if (++_quadMisses >= 2) _quad = null;
        return;
      }
      _quadMisses = 0;
      _quad = q;
    } catch (_) {
      // кадр не вдалося прочитати - спробуємо наступного разу
    } finally {
      _analysing = false;
    }
  }

  /// «Зняти»: відлік 2-1 (разом 1,5 с, інтерфейс сховано), потім знімок. Дотик до екрана скасовує відлік.
  void _startShoot() {
    if (_countdown != null || _capturing || _done) return;
    setState(() => _countdown = 2);
    _cdTimer?.cancel();
    _cdTimer = Timer.periodic(QrScanScreen.shootCountdown, (t) async {
      if (!mounted || _done || _countdown == null) {
        t.cancel();
        return;
      }
      final next = _countdown! - 1;
      if (next > 0) {
        setState(() => _countdown = next);
        return;
      }
      t.cancel();
      setState(() => _countdown = 0);
      await _captureReceipt(_quad);
      if (mounted && !_done) setState(() => _countdown = null);
    });
  }

  void _cancelShoot() {
    if (_countdown == null || _countdown == 0) return;
    _cdTimer?.cancel();
    setState(() => _countdown = null);
  }

  /// Зберегти чек із екрана (обрізаний по контуру) й відкрити таблицю витрати.
  Future<void> _captureReceipt(ReceiptQuad? q) async {
    final repo = widget.receiptRepo;
    if ((repo == null && !widget.receiptPick) || _capturing || _done) return;
    _capturing = true;
    try {
      final ro = _previewKey.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary) return;
      final full = await ro.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
      final xs = q == null ? const [0.0, 1.0] : [for (final c in q.corners) c.dx];
      final ys = q == null ? const [0.0, 1.0] : [for (final c in q.corners) c.dy];
      final x0 = (xs.reduce((a, b) => a < b ? a : b) - 0.03).clamp(0.0, 1.0);
      final x1 = (xs.reduce((a, b) => a > b ? a : b) + 0.03).clamp(0.0, 1.0);
      final y0 = (ys.reduce((a, b) => a < b ? a : b) - 0.03).clamp(0.0, 1.0);
      final y1 = (ys.reduce((a, b) => a > b ? a : b) + 0.03).clamp(0.0, 1.0);
      final src = Rect.fromLTRB(x0 * full.width, y0 * full.height, x1 * full.width, y1 * full.height);
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(
          full, src, Rect.fromLTWH(0, 0, src.width, src.height), Paint()..filterQuality = FilterQuality.high);
      final crop = await rec.endRecording().toImage(src.width.round(), src.height.round());
      full.dispose();
      final png = await crop.toByteData(format: ui.ImageByteFormat.png);
      crop.dispose();
      if (png == null || !mounted || _done) return;
      final file = File('${Directory.systemTemp.path}/receipt_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(png.buffer.asUint8List(), flush: true);
      if (!mounted || _done) return;
      _done = true;
      HapticFeedback.mediumImpact();
      // фіксація: знімок лишається на екрані, щоб було видно, що вийшло
      setState(() => _frozen = png.buffer.asUint8List());
      await Future<void>.delayed(QrScanScreen.receiptHold);
      if (!mounted) return;
      await _useReceipt(file.path);
    } catch (_) {
      // знімок не вдався - можна ще раз
    } finally {
      _capturing = false;
    }
  }

  /// Фото чека готове: назад у відкриту витрату чи в нову.
  Future<void> _useReceipt(String path) async {
    final repo = widget.receiptRepo;
    if (repo == null) {
      Navigator.of(context).pop(path);
      return;
    }
    await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => FinAddScreen(repo: repo, kind: kFinExpense, imagePath: path)));
  }

  /// «З галереї»: готове фото чека замість знімка. Скасували вибір - камера працює далі.
  Future<void> _fromGallery() async {
    if (_manualOpen || _capturing || _done || _countdown != null) return;
    _manualOpen = true;
    String? path;
    try {
      path = await (QrScanScreen.debugGallery?.call() ?? pickReceiptPhoto(camera: false));
    } catch (_) {
      // галерею не вдалося відкрити (немає дозволу) - лишається камера
    } finally {
      _manualOpen = false;
    }
    if (path == null || !mounted || _done) return;
    _done = true;
    await _useReceipt(path);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done || _manualOpen || _receipt || _bBusy) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue?.trim();
      if (v != null && v.isNotEmpty) {
        final now = DateTime.now();
        _anySeen = now;
        if (v == _ignoreCode) return;
        if (v != _qr) {
          _qr = v;
          _qrSince = now;
        }
        _qrSeen = now;
        return;
      }
    }
  }

  Future<void> _manual() async {
    if (_manualOpen || _done) return;
    _manualOpen = true;
    String? v;
    try {
      v = await _manualEntry(context);
    } finally {
      _manualOpen = false;
    }
    if (v == null || !mounted || _done) return;
    if (widget.bind != null) {
      unawaited(_bindCurrent(v));
      return;
    }
    _popCode(v);
  }

  // ---------------------------------------------------------------------
  // прив'язка підряд
  // ---------------------------------------------------------------------

  List<QrBindTarget> get _targets => widget.bind!.targets;
  QrBindTarget get _cur => _targets[_bi];
  bool _pending(int i) => !_bLinked.contains(_targets[i].id) && !_bSkipped.contains(_targets[i].id);

  void _toast(String text) {
    _toastTimer?.cancel();
    setState(() => _bToast = text);
    _toastTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _bToast = null);
    });
  }

  void _bFinish() {
    if (_done) return;
    _done = true;
    Navigator.of(context).pop(QrBindSummary({..._bLinked}, {..._bSkipped}));
  }

  /// Наступний вулик, якому ще треба наліпку (по колу); немає - сеанс закінчено.
  void _bAdvance() {
    final n = _targets.length;
    for (var k = 1; k <= n; k++) {
      final i = (_bi + k) % n;
      if (_pending(i)) {
        setState(() {
          _bi = i;
          _qr = null;
          _qrSince = null;
        });
        return;
      }
    }
    _bFinish();
  }

  void _bGo(int delta) {
    final n = _targets.length;
    setState(() {
      _bi = (_bi + delta) % n;
      if (_bi < 0) _bi += n;
      _qr = null;
      _qrSince = null;
    });
  }

  void _bSkip() {
    if (_bBusy) return;
    _bSkipped.add(_cur.id);
    _bAdvance();
  }

  Future<void> _bindCurrent(String code) async {
    final cfg = widget.bind!;
    if (_bBusy || _done) return;
    final t = _cur;
    _bBusy = true;
    _qr = null;
    _qrSince = null;
    try {
      final r = await cfg.bind(t, code);
      if (!mounted) return;
      _ignoreCode = code; // доки наліпку не приберуть, вона не рахується знову
      _anySeen = DateTime.now();
      if (r == QrBindResult.linked) {
        unawaited(HapticFeedback.heavyImpact());
        unawaited(SystemSound.play(SystemSoundType.click));
        _bLinked.add(t.id);
        _bSkipped.remove(t.id);
        _toast(tr.bindLinked(t.name));
        _bAdvance();
      }
    } finally {
      _bBusy = false;
    }
  }

  /// «Список»: вулики без наліпки з пошуком; тап - сканер переходить на цей вулик.
  Future<void> _bList() async {
    if (_manualOpen || _done) return;
    _manualOpen = true;
    int? picked;
    try {
      picked = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) {
          var query = '';
          return StatefulBuilder(builder: (ctx, setS) {
            final q = query.trim().toLowerCase();
            final rows = [
              for (var i = 0; i < _targets.length; i++)
                if (!_bLinked.contains(_targets[i].id) &&
                    (q.isEmpty || _targets[i].name.toLowerCase().contains(q)))
                  i
            ];
            final left = _targets.length - _bLinked.length;
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.75,
                // боком із клавіатурою список гортається разом із пошуком
                child: MinHeight(260, child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(tr.bindWithoutLabel(left),
                        style: TextStyle(
                            color: AppColors.text, fontSize: 17, fontWeight: FontWeight.bold)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TextField(
                      key: const ValueKey('bind-search'),
                      onChanged: (v) => setS(() => query = v),
                      decoration: InputDecoration(
                          prefixIcon: const Icon(TablerIcons.search), hintText: tr.bindSearch),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, k) {
                        final i = rows[k];
                        final t = _targets[i];
                        final skipped = _bSkipped.contains(t.id);
                        return ListTile(
                          key: ValueKey('bind-row-${t.id}'),
                          title: Text(t.name, style: TextStyle(color: AppColors.text)),
                          trailing: Text(
                              i == _bi ? tr.bindNow : (skipped ? tr.bindSkippedMark : ''),
                              style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                          onTap: () => Navigator.pop(ctx, i),
                        );
                      },
                    ),
                  ),
                ])),
              ),
            );
          });
        },
      );
    } finally {
      _manualOpen = false;
    }
    if (picked == null || !mounted) return;
    setState(() {
      _bi = picked!;
      _bSkipped.remove(_cur.id);
      _qr = null;
      _qrSince = null;
    });
  }

  /// Шапка сканера в прив'язці підряд: прогрес і сусідні вулики.
  Widget _bindHeader() {
    final n = _targets.length;
    final done = _bLinked.length + _bSkipped.length;
    Widget side(int i, {required bool next}) {
      if (n < 2) return const SizedBox(width: 90);
      final t = _targets[(i % n + n) % n];
      final ok = _bLinked.contains(t.id);
      return SizedBox(
        width: 90,
        child: Text(next ? '${t.name} ›' : '‹ ${t.name}${ok ? ' ✓' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: next ? TextAlign.left : TextAlign.right,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr.bindProgress(done, n, _bLinked.length, _bSkipped.length),
            key: const ValueKey('bind-progress'),
            style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: n == 0 ? 0 : done / n,
            minHeight: 8,
            color: AppColors.qrLinked,
            backgroundColor: Colors.white24,
          ),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(child: side(_bi - 1, next: false)),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(color: AppColors.hive, borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(_cur.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Color(0xFF3A2008), fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
          Flexible(child: side(_bi + 1, next: true)),
        ]),
      ]),
    );
  }

  String get _hint {
    if (_qr != null) return tr.qrFound;
    return _receipt
        ? tr.qrReceiptHint
        : tr.qrHint;
  }

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    final left = (QrScanScreen.qrHold.inMilliseconds / 1000 * (1 - p)).ceil().clamp(1, 9);
    final bind = widget.bind;
    return PopScope(
      canPop: bind == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _done = true;
        } else {
          _bFinish(); // «назад» у прив'язці підряд - підсумок
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(children: [
            Positioned.fill(
              child: RepaintBoundary(
                key: _previewKey,
                child: (bind != null || widget.receiptPick) && !qrCameraAvailable
                    ? const ColoredBox(color: Colors.black)
                    : MobileScanner(controller: _ctrl, onDetect: _onDetect),
              ),
            ),
            // прив'язка підряд: гортання вліво-вправо - інший вулик
            if (bind != null)
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('bind-swipe'),
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -300) _bGo(1);
                    if (v > 300) _bGo(-1);
                  },
                ),
              ),
            // рамка: QR - квадрат у центрі, чек - його контур
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _FramePainter(
                    quad: _quad,
                    qr: _qr != null,
                    idleFrame: !_receipt,
                    progress: p,
                    color: AppColors.accent,
                  ),
                  child: Center(
                    child: _qr != null && p < 1
                        ? Text('$left',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 54,
                                fontWeight: FontWeight.w800,
                                shadows: [Shadow(blurRadius: 8, color: Colors.black87)]))
                        : null,
                  ),
                ),
              ),
            ),
            if (_frozen != null)
              Positioned.fill(
                key: const ValueKey('receipt-frozen'),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  builder: (_, v, child) => Opacity(opacity: v, child: child),
                  child: ColoredBox(
                    color: Colors.black,
                    child: Stack(fit: StackFit.expand, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 72, 20, 96),
                        child: Image.memory(_frozen!, fit: BoxFit.contain, gaplessPlayback: true),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 40,
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(TablerIcons.circle_check, color: AppColors.accent, size: 26),
                          const SizedBox(width: 8),
                          Text(tr.receiptCaptured,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            if (_countdown != null && _countdown! > 0)
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('shoot-cancel'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _cancelShoot,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$_countdown',
                          key: const ValueKey('shoot-count'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 120,
                              fontWeight: FontWeight.w800,
                              shadows: [Shadow(blurRadius: 12, color: Colors.black87)])),
                      Text(tr.shootHold,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              shadows: [Shadow(blurRadius: 8, color: Colors.black87)])),
                    ]),
                  ),
                ),
              ),
            if (_countdown == null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: Colors.black54,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TopBar(
                      title: bind != null
                          ? tr.bindLabelFor(_cur.name)
                          : (_switchOn ? tr.scan : (_receipt ? tr.scanReceipt : (widget.title ?? tr.scanQr))),
                      onBack: () {
                        if (_done) return;
                        if (bind != null) {
                          _bFinish();
                          return;
                        }
                        _done = true; // камера ще працює під час закриття - не закривати вдруге
                        Navigator.pop(context);
                      }),
                  if (bind != null) _bindHeader(),
                  if (_switchOn) _modeSwitch(),
                ]),
              ),
            ),
            if (bind != null && _bToast != null)
              Positioned(
                top: 150,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      key: const ValueKey('bind-toast'),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                          color: AppColors.qrLinked, borderRadius: BorderRadius.circular(18)),
                      child: Text(_bToast!,
                          style: const TextStyle(
                              color: Color(0xFF06240F), fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                  ),
                ),
              ),
            if (bind != null && _targets.length > 1) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  key: const ValueKey('bind-prev'),
                  tooltip: tr.bindPrevHive,
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  icon: const Icon(TablerIcons.chevron_left, color: Colors.white, size: 28),
                  onPressed: () => _bGo(-1),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  key: const ValueKey('bind-next'),
                  tooltip: tr.bindNextHive,
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  icon: const Icon(TablerIcons.chevron_right, color: Colors.white, size: 28),
                  onPressed: () => _bGo(1),
                ),
              ),
            ],
            if (_countdown == null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(bind != null && _qr == null ? tr.bindAimHint : _hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        shadows: [Shadow(blurRadius: 6, color: Colors.black87)])),
                const SizedBox(height: 12),
                if (_receipt) ...[
                  ButtonRow(gap: 8, buttons: [
                    PillButton(
                      text: tr.fromGallery,
                      bg: AppColors.darkBtn,
                      fg: AppColors.text,
                      height: 48,
                      onPressed: _fromGallery,
                    ),
                    PillButton(
                      text: tr.shoot,
                      bg: AppColors.accent,
                      height: 48,
                      onPressed: _startShoot,
                    ),
                  ]),
                  const SizedBox(height: 8),
                ],
                if (!_receipt)
                PillButton(
                  text: tr.qrEnterManually,
                  bg: AppColors.roundBtn,
                  fg: AppColors.text,
                  height: 44,
                  width: double.infinity,
                  onPressed: _manual,
                ),
                if (bind != null) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: PillButton(
                        text: tr.bindList,
                        bg: AppColors.neutralBtn,
                        fg: AppColors.text,
                        height: 44,
                        onPressed: _bList,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PillButton(
                        text: tr.skip,
                        bg: AppColors.neutralBtn,
                        fg: AppColors.text,
                        height: 44,
                        onPressed: _bSkip,
                      ),
                    ),
                  ]),
                ],
                if (!_receipt && widget.skipLabel != null) ...[
                  const SizedBox(height: 8),
                  PillButton(
                    text: widget.skipLabel!,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    height: 44,
                    width: double.infinity,
                    onPressed: () {
                      if (_done) return;
                      _done = true;
                      Navigator.of(context).pop(kQrSkip);
                    },
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Рамка на камері: тьмяний приціл, коли нічого не видно; рамка коду чи
/// контур чека з індикатором витриманого часу, коли щось знайдено.
class _FramePainter extends CustomPainter {
  final ReceiptQuad? quad;
  final bool qr;
  final bool idleFrame;
  final double progress;
  final Color color;
  const _FramePainter(
      {required this.quad, required this.qr, required this.idleFrame, required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    Path path;
    var found = true;
    if (qr) {
      final r = Rect.fromCenter(center: size.center(Offset.zero), width: 240, height: 240);
      path = Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(20)));
    } else if (quad != null) {
      final pts = [for (final c in quad!.corners) Offset(c.dx * size.width, c.dy * size.height)];
      path = Path()..addPolygon(pts, true);
    } else {
      found = false;
      final r = Rect.fromCenter(center: size.center(Offset.zero), width: 240, height: 240);
      path = Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(20)));
    }
    if (!found) {
      if (!idleFrame) return;
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Colors.white38);
      return;
    }
    // знайдене: напівпрозора заливка, тонка рамка й товстий індикатор часу
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.12 + 0.18 * progress));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: 0.5));
    final bar = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * progress), bar);
    }
  }

  @override
  bool shouldRepaint(_FramePainter o) =>
      o.progress != progress || o.qr != qr || o.quad != quad || o.idleFrame != idleFrame;
}
