import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/logic/fin_analytics.dart';
import 'package:apiary/screens/fin_category_trend_screen.dart';
import 'package:apiary/screens/finance_screen.dart' show FinHistoryScreen;
import 'package:apiary/screens/fin_stats_screen.dart';
import 'package:apiary/ui/fin_style.dart' show uah;
import 'package:apiary/ui/theme.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

FinEntry _e(String kind, double amount, DateTime d, {String? cat}) => FinEntry(
    id: '$d$amount$cat',
    kind: kind,
    categoryId: cat,
    amount: amount,
    date: d,
    title: '',
    lineCount: 0,
    cancelled: false,
    fromStock: false);

void main() {
  group('розподіл за правилом Парето', () {
    test('до шести категорій - усі своїм кольором, без «Інше»', () {
      final s = finParetoSlices({'a': 50, 'b': 20, 'c': 10, 'd': 10, 'e': 5, 'f': 5});
      expect(s.length, 6);
      expect(s.any((x) => x.isRest), isFalse);
      expect(s.first.key, 'a');
    });

    test('більше шести: категорії до 80% окремо, решта - в «Інше» останнім', () {
      final s = finParetoSlices({'a': 50, 'b': 20, 'c': 10, 'd': 5, 'e': 5, 'f': 4, 'g': 3, 'h': 3});
      expect(s.map((x) => x.key), ['a', 'b', 'c', null]);
      expect(s.last.isRest, isTrue);
      expect(s.last.amount, 20);
      expect(s.fold(0.0, (a, x) => a + x.amount), 100);
    });

    test('окремо не більше п\'яти кольорів, коли розподіл рівний', () {
      final s = finParetoSlices({for (var i = 0; i < 10; i++) 'k$i': 10});
      expect(s.where((x) => !x.isRest).length, 5);
      expect(s.last.isRest, isTrue);
      expect(s.last.amount, 50);
    });

    test('нулі пропускаються, порожнє дає порожнє', () {
      expect(finParetoSlices({'a': 0, 'b': 0}), isEmpty);
      expect(finParetoSlices({}), isEmpty);
    });
  });

  group('карта контролю', () {
    test('середнє, медіана, вибіркове відхилення й межі', () {
      final s = finControlStats([2, 4, 4, 4, 5, 5, 7, 9]);
      expect(s.mean, 5);
      expect(s.median, 4.5);
      expect(s.sd, closeTo(2.138, 0.001));
      expect(s.high, closeTo(5 + 2 * 2.138, 0.01));
      expect(s.low, closeTo(5 - 2 * 2.138, 0.01));
      expect(s.outside, isEmpty);
    });

    test('місяць поза межами нормальності знаходиться, нижня межа не нижча за нуль', () {
      final s = finControlStats([1, 1, 1, 1, 1, 1, 1, 1, 1, 10]);
      expect(s.low, 0);
      expect(s.outside, [9]);
    });

    test('одна точка й порожній ряд не ламають розрахунок', () {
      expect(finControlStats([5]).sd, 0);
      expect(finControlStats([5]).outside, isEmpty);
      expect(finControlStats([]).mean, 0);
    });

    test('сума категорії по місяцях: лише свій рік, вид і категорія', () {
      final v = finCategoryMonths([
        _e(kFinExpense, 100, DateTime(2026, 3, 5), cat: 'x'),
        _e(kFinExpense, 50, DateTime(2026, 3, 20), cat: 'x'),
        _e(kFinExpense, 70, DateTime(2026, 3, 20), cat: 'y'),
        _e(kFinIncome, 999, DateTime(2026, 3, 1), cat: 'x'),
        _e(kFinExpense, 5, DateTime(2025, 3, 1), cat: 'x'),
      ], 2026, 'x', kind: kFinExpense);
      expect(v[2], 150);
      expect(v.fold(0.0, (a, b) => a + b), 150);
    });

    test('скільки місяців року мають дані', () {
      final now = DateTime(2026, 11, 22);
      expect(finMonthsWithData(2026, now), 11);
      expect(finMonthsWithData(2025, now), 12);
      expect(finMonthsWithData(2027, now), 0);
    });
  });

  group('екрани', () {
    late Repository repo;
    setUpAll(sqfliteFfiInit);
    setUp(() async {
      final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
      repo = Repository(db);
      await repo.init();
    });
    tearDown(() async => repo.db.close());

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
    }


    testWidgets('статистика словами: вердикт, найбільша стаття; дотик по ній - її місяці, ще дотик - операції', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final a = await repo.addFinCategory('Цукор', kFinExpense, icon: 'hair');
      final b = await repo.addFinCategory('Пальне', kFinExpense, icon: 'hair');
      final now = DateTime.now();
      await repo.addFinOp(kind: kFinExpense, categoryId: a, amount: 300, date: now);
      await repo.addFinOp(kind: kFinExpense, categoryId: b, amount: 100, date: now);
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: FinStatsScreen(repo: repo)));
      await settle(tester);
      expect(find.textContaining('Витрачено на', findRichText: true), findsWidgets);
      expect(find.textContaining('«Цукор»', findRichText: true), findsWidgets);
      await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'stat-expense'));
      await settle(tester);
      await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'stat-top'));
      await settle(tester);
      expect(find.byType(FinHistoryScreen), findsNothing);
      await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'stat-top-again'));
      await settle(tester);
      expect(find.byType(FinHistoryScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
