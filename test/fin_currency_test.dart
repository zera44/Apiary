import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/fin_transfers_screen.dart';
import 'package:apiary/ui/fin_stats_view.dart';
import 'package:apiary/ui/fin_style.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Рахунок у євро чи доларах - зі своїм знаком, а не з ₴.
void main() {
  late Repository repo;
  const nb = '\u00A0';

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
    await repo.setMeta('fin_rates',
        '{"at":${DateTime.now().millisecondsSinceEpoch},"rates":{"EUR":50,"USD":40}}');
  });
  tearDown(() async {
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  test('money і uah: знак валюти', () {
    expect(money(100, 'EUR'), '100$nb€');
    expect(money(-1250.5, 'USD').endsWith('$nb\$'), isTrue);
    expect(money(7, 'PLN'), '7${nb}PLN');
    expect(money(0, 'EUR'), '0$nb€');
    expect(uah(100), '100$nb₴');
    for (final c in kFinCurrencies) {
      if (c != kFinUah) expect(money(12345.67, c).contains('₴'), isFalse, reason: c);
    }
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(), builder: (context, child) => AppTextScale.apply(child!), home: screen));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('рахунки, перекази й новий переказ - у валюті рахунку', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 1600);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await repo.defaultFinAccountId();
      final eur = await repo.addFinAccount('Євро безпека', startBalance: 100, currency: 'EUR');
      final usd = await repo.addFinAccount('Долари', startBalance: 30, currency: 'USD');
      await repo.addFinTransfer(fromId: eur, toId: usd, amount: 20, toAmount: 25, date: DateTime.now());
    });
    for (final scale in [AppTextScale.levels.first, AppTextScale.levels.last]) {
      AppTextScale.value.value = scale;
      await show(tester, FinAccountsScreen(repo: repo));
      expect(find.text('80$nb€'), findsOneWidget, reason: '$scale');
      expect(find.text('55$nb\$'), findsOneWidget, reason: '$scale');
      expect(find.text('≈ ${uah(4000)}'), findsOneWidget, reason: '$scale');
      await tester.pumpWidget(const SizedBox());
      await show(tester, FinTransfersScreen(repo: repo));
      expect(find.text('20$nb€'), findsOneWidget, reason: '$scale');
      expect(find.text('→ 25$nb\$'), findsOneWidget, reason: '$scale');
      await tester.pumpWidget(const SizedBox());
    }
    await show(tester, FinTransferScreen(repo: repo));
    await tester.tap(find.byKey(const ValueKey('fin-transfer-from')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('80$nb€'), findsOneWidget);
    expect(find.text('55$nb\$'), findsOneWidget);
  });

  testWidgets('не в «Загалом»: око в рядку суми, а не під назвою', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1600);
    addTearDown(tester.view.reset);
    AppTextScale.value.value = AppTextScale.levels.last;
    await tester.runAsync(() => repo.addFinAccount('Резервні кошти', startBalance: 1594.2, inTotal: false));
    await show(tester, FinAccountsScreen(repo: repo));
    final sum = tester.getRect(find.text(uah(1594.2)).last);
    final eye = tester.getRect(find.byIcon(TablerIcons.eye_off).last);
    expect(eye.center.dy, closeTo(sum.center.dy, 4));
    expect(eye.left, greaterThan(sum.right));
  });

  test('запис без рахунку - на гривневий, хоч першим стоїть валютний', () async {
    final eur = await repo.addFinAccount('Євро', startBalance: 100, currency: 'EUR');
    final cash = await repo.addFinAccount('Готівка', startBalance: 1000);
    await repo.addFinOp(kind: kFinExpense, categoryId: null, amount: 200, date: DateTime.now());
    final b = await repo.finAccountBalances();
    expect(b[eur], 100);
    expect(b[cash], 800);
  });

  test('запис на валютний рахунок без суми в ній - за курсом', () async {
    final eur = await repo.addFinAccount('Євро', startBalance: 100, currency: 'EUR');
    await repo.addFinOp(kind: kFinExpense, categoryId: null, amount: 200, date: DateTime.now());
    expect((await repo.finAccountBalances())[eur], 96); // 200 ₴ / 50
  });

  test('перекази за період: без курсу не рахуються гривнями', () async {
    final eur = await repo.addFinAccount('Євро', currency: 'EUR');
    final usd = await repo.addFinAccount('Долари', currency: 'USD');
    await repo.addFinTransfer(fromId: eur, toId: usd, amount: 20, toAmount: 25, date: DateTime.now());
    final now = DateTime.now();
    final list = await repo.listFinTransfers(
        from: now.subtract(const Duration(days: 1)), to: now.add(const Duration(days: 1)));
    final acc = await repo.finAccountMap();
    expect(finTransfersTotal(list, acc, const {'UAH': 1, 'EUR': 50}), 1000);
    expect(finTransfersTotal(list, acc, const {'UAH': 1}), 0);
  });
}
