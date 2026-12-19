import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/l10n/strings_en.dart';
import 'package:apiary/logic/stock_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => L10n.debugOverride(null));

  test('одиниці складу англійською - перекладені, збережене значення те саме', () {
    L10n.debugOverride(const AppStringsEn());
    expect(stockUnit('шт'), 'pcs');
    expect(stockUnit('упаковка'), 'pack');
    expect(stockUnit('бідон'), 'бідон'); // своя одиниця - як є
    for (final u in kStockUnits) {
      expect(RegExp('[а-яіїєґ]').hasMatch(stockUnit(u)), isFalse, reason: u);
    }
  });

  test('українською - як є', () {
    L10n.debugOverride(null);
    for (final u in kStockUnits) {
      expect(stockUnit(u), u);
    }
  });
}
