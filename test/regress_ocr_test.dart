// Тимчасова перевірка: старий і новий розбір чеків на тих самих фрагментах OCR усіх розмічених чеків.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:apiary/logic/fz2/frag_text.dart';
import 'package:apiary/logic/fz2/fz2.dart';
import 'package:apiary/logic/fz2/receipt_rows.dart' as nr;
import 'package:apiary/logic/fz2/wrapped_sums.dart';
import 'package:apiary/logic/receipt_parser.dart' as np;
import 'package:flutter_test/flutter_test.dart';

import 'regress_old/receipt_parser.dart' as op;
import 'regress_old/receipt_rows.dart' as orr;

List<Frag> _load(File f) => [
      for (final m in (jsonDecode(f.readAsStringSync()) as List).cast<Map<String, dynamic>>())
        Frag(
          text: m['t'] as String,
          x: ((m['x0'] as num) + (m['x1'] as num)) / 2,
          y: (m['y'] as num).toDouble(),
          w: ((m['x1'] as num) - (m['x0'] as num)).toDouble(),
          h: (m['h'] as num).toDouble(),
          xLeft: (m['x0'] as num).toDouble(),
          xRight: (m['x1'] as num).toDouble(),
        )
    ];

String _r(double? v) => v == null ? '-' : v.toStringAsFixed(2);
bool _ok(double s, double? t) => s > 0 && t != null && (s - t).abs() <= 0.02;

void main() {
  test('регресія розбору чеків', () {
    final files = Directory('test/regress_data').listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    var fzOld = 0, fzNew = 0, txOld = 0, txNew = 0, diff = 0;
    for (final f in files) {
      final id = f.uri.pathSegments.last.split('.').first;
      String fz(dynamic r) {
        final s = (r.rows as List).fold<double>(0, (a, x) => a + ((x.sum as double?) ?? 0));
        return '${(r.rows as List).length},${_r(s)},${_r(r.total as double?)}';
      }

      // старе
      final fo = _load(f);
      final ro = orr.markReceipt(fo);
      final so = ro.rows.fold<double>(0, (a, x) => a + (x.sum ?? 0));
      final to = fragLines(_load(f)).join('\n');
      final po = op.parseReceipt(to, fillMissing: false);
      final pso = po.fold<double>(0, (a, x) => a + x.total);
      final dO = op.receiptDeclaredTotal(to);
      // нове (як у застосунку: спершу склеювання розірваних сум)
      final fn = _load(f);
      joinWrappedSums(fn);
      final rn = nr.markReceipt(fn);
      final sn = rn.rows.fold<double>(0, (a, x) => a + (x.sum ?? 0));
      final tn = fragLines(fn).join('\n');
      final pn = np.parseReceipt(tn, fillMissing: false);
      final psn = pn.fold<double>(0, (a, x) => a + x.total);
      final dN = np.receiptDeclaredTotal(tn);

      if (_ok(so, ro.total)) fzOld++;
      if (_ok(sn, rn.total)) fzNew++;
      if (_ok(pso, dO)) txOld++;
      if (_ok(psn, dN)) txNew++;
      final a = 'fz ${fz(ro)} | tx ${po.length},${_r(pso)},${_r(dO)}';
      final b = 'fz ${fz(rn)} | tx ${pn.length},${_r(psn)},${_r(dN)}';
      if (a != b) {
        diff++;
        print('REGDIFF $id OLD $a  NEW $b');
      }
    }
    print('REGSUM files ${files.length} diff $diff | fz ok old $fzOld new $fzNew | tx ok old $txOld new $txNew');
  });
}
