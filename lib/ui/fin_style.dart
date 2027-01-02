import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/fin_accounts.dart' show kFinUah;
import '../data/finance.dart';
import '../logic/stock_format.dart';
import 'common.dart';
import 'icons.dart';
import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';

/// Значки категорій фінансів (ключ зберігається в базі). Значення: [IconData]
/// з Tabler або назва власного значка з реєстру (assets/icons).
const Map<String, Object> kFinIcons = {
  'feed': TablerIcons.basket,
  'medicine': TablerIcons.pill,
  'frame': 'frame',
  'honey': 'hexagon',
  'jar': 'honey_jar',
  'car': TablerIcons.car,
  'tool': TablerIcons.tool,
  'drop': TablerIcons.droplet,
  'scale': TablerIcons.scale,
  'home': TablerIcons.home,
  'doc': TablerIcons.receipt,
  'other': TablerIcons.dots,
};

/// Значки рахунків (гаманців).
const Map<String, Object> kFinAccountIcons = {
  'payments': TablerIcons.cash,
  'card': TablerIcons.credit_card,
  'bank': TablerIcons.building_bank,
  'savings': TablerIcons.pig_money,
  'wallet': TablerIcons.wallet,
  'safe': TablerIcons.lock,
};

/// Каталог значків за групами (назви груп - `tr.finIconGroups`, у тому ж
/// порядку). Ключ зберігається в базі, тож наявні ключі не змінюємо.
const List<Map<String, Object>> kFinIconGroups = [
  // Гроші й банки
  {
    'payments': TablerIcons.cash,
    'card': TablerIcons.credit_card,
    'bank': TablerIcons.building_bank,
    'savings': TablerIcons.pig_money,
    'wallet': TablerIcons.wallet,
    'safe': TablerIcons.lock,
    'dollar': TablerIcons.currency_dollar,
    'euro': TablerIcons.currency_euro,
    'hryvnia': TablerIcons.currency_hryvnia,
    'coin': TablerIcons.coin,
    'coins': TablerIcons.coins,
    'exchange': TablerIcons.arrows_left_right,
    'phone_pay': TablerIcons.device_mobile,
    'contactless': TablerIcons.credit_card_pay,
    'invest': TablerIcons.chart_line,
    'percent': TablerIcons.percentage,
    'shield': TablerIcons.shield,
    'briefcase': TablerIcons.briefcase,
    'gift_card': TablerIcons.gift_card,
    'group': TablerIcons.topology_star,
    'gift_money': TablerIcons.gift,
    'calc': TablerIcons.calculator,
  },
  // Пасіка
  {
    'hive': 'beehive',
    'skep': 'skep',
    'frame': 'frame',
    'extractor': 'extractor',
    'jar': 'honey_jar',
    'smoker': 'smoker',
    'queen_cell': 'queen_cell',
    'wax': 'wax',
    'sugar': 'sugar',
    'treatment': 'treatment',
    'barrel': 'barrel',
    'flower': 'honey_plants',
    'veil': 'veil',
    'bee': 'bee',
    'honey': 'hexagon',
    'feed': TablerIcons.basket,
    'medicine': TablerIcons.pill,
    'drop': TablerIcons.droplet,
    'scale': TablerIcons.scale,
    'tool': TablerIcons.tool,
  },
  // Ферма
  {
    'tractor': TablerIcons.tractor,
    'tree': TablerIcons.tree,
    'trees': TablerIcons.trees,
    'sprout': TablerIcons.seeding,
    'barn': TablerIcons.building_warehouse,
    'fence': TablerIcons.fence,
    'apple': TablerIcons.apple,
    'factory': TablerIcons.building_factory,
  },
  // Транспорт
  {
    'car': TablerIcons.car,
    'fuel': TablerIcons.gas_station,
    'truck': TablerIcons.truck,
    'train': TablerIcons.train,
    'bus': TablerIcons.bus,
    'moto': TablerIcons.motorbike,
    'bike': TablerIcons.bike,
    'plane': TablerIcons.plane,
    'parking': TablerIcons.parking,
    'garage': TablerIcons.car_garage,
    'ship': TablerIcons.ship,
  },
  // Дім і комуналка
  {
    'home': TablerIcons.home,
    'cottage': TablerIcons.building_cottage,
    'light': TablerIcons.bulb,
    'fire': TablerIcons.flame,
    'wifi': TablerIcons.wifi,
    'phone': TablerIcons.phone,
    'heat': TablerIcons.temperature,
    'repair': TablerIcons.hammer,
    'tools': TablerIcons.tools,
    'plug': TablerIcons.plug,
    'doc': TablerIcons.receipt,
  },
  // Покупки й їжа
  {
    'cart': TablerIcons.shopping_cart,
    'store': TablerIcons.building_store,
    'shirt': TablerIcons.shirt,
    'phone_buy': TablerIcons.device_mobile,
    'devices': TablerIcons.device_laptop,
    'food': TablerIcons.bread,
    'coffee': TablerIcons.coffee,
    'drink': TablerIcons.beer,
    'pizza': TablerIcons.pizza,
    'gift': TablerIcons.gift,
  },
  // Краса й здоров'я
  {
    'hair': TablerIcons.scissors,
    'shave': TablerIcons.razor,
    'makeup': TablerIcons.brush,
    'spray': TablerIcons.spray,
    'perfume': TablerIcons.perfume,
    'manicure': TablerIcons.hand_finger,
    'massage': TablerIcons.massage,
    'bath': TablerIcons.bath,
    'beauty': TablerIcons.sparkles,
    'smile': TablerIcons.mood_smile,
    'glasses': TablerIcons.eyeglass,
    'yoga': TablerIcons.yoga,
    'gym': TablerIcons.barbell,
    'health': TablerIcons.heart,
    'pulse': TablerIcons.heartbeat,
    'doctor': TablerIcons.stethoscope,
    'tooth': TablerIcons.dental,
    'vaccine': TablerIcons.vaccine,
    'first_aid': TablerIcons.first_aid_kit,
    'bandage': TablerIcons.bandage,
  },
  // Сім'я й тварини
  {
    'baby': TablerIcons.baby_carriage,
    'bottle': TablerIcons.baby_bottle,
    'family': TablerIcons.users,
    'pet': TablerIcons.paw,
    'dog': TablerIcons.dog,
    'cat': TablerIcons.cat,
  },
  // Розваги й освіта
  {
    'school': TablerIcons.school,
    'book': TablerIcons.book,
    'movie': TablerIcons.movie,
    'music': TablerIcons.music,
    'sport': TablerIcons.ball_football,
    'travel': TablerIcons.luggage,
    'camp': TablerIcons.tent,
    'ticket': TablerIcons.ticket,
    'trophy': TablerIcons.trophy,
    'swim': TablerIcons.swimming,
    'campfire': TablerIcons.campfire,
  },
  // Інше
  {
    'other': TablerIcons.dots,
  },
];

/// Значок за ключем: Tabler або власний SVG.
Widget finIconWidget(String key, {required double size, required Color color}) {
  Object? v = kFinIcons[key] ?? kFinAccountIcons[key];
  if (v == null) {
    for (final g in kFinIconGroups) {
      v = g[key];
      if (v != null) break;
    }
  }
  v ??= TablerIcons.dots;
  if (v is String) return AppIcon(v, size: size, color: color);
  return Icon(v as IconData, size: size, color: color);
}
/// Кольори категорій (ключ -> колір). Порядок = порядок на екрані: по 6 в
/// рядку; зліва направо відтінок (червоні, жовті, зелені, сині, фіолетові,
/// рожеві), зверху вниз від світлих до темних; останній рядок - сірі й коричневі.
const Map<String, Color> kFinColors = {
  'coral': Color(0xFFE8795A),
  'sand': Color(0xFFD9C08A),
  'mint': Color(0xFF7CCBA2),
  'cyan': Color(0xFF5BB8D0),
  'lavender': Color(0xFFA99AD8),
  'blush': Color(0xFFF4B8CC),
  'orange': Color(0xFFE8672A),
  'light': Color(0xFFF3C969),
  'green': Color(0xFF4FA36A),
  'sky': Color(0xFF6E9FB8),
  'indigo': Color(0xFF6B6CC4),
  'pink': Color(0xFFE88FB4),
  'terra': Color(0xFFCD4C28),
  'lime': Color(0xFFB7C94A),
  'aqua': Color(0xFF2FA7A0),
  'teal': Color(0xFF3E9C97),
  'violet': Color(0xFF8E5CC4),
  'rose': Color(0xFFD9708A),
  'crimson': Color(0xFFB8323F),
  'amber': Color(0xFFF5B82E),
  'olive': Color(0xFF8E9D3D),
  'blue': Color(0xFF4A7FC1),
  'purple': Color(0xFF6E3F8F),
  'magenta': Color(0xFFC25BA8),
  'brown': Color(0xFF7A4E32),
  'honey': Color(0xFFED9D2F),
  'moss': Color(0xFF5E7A32),
  'navy': Color(0xFF2F5C8F),
  'plum': Color(0xFF9B6A9E),
  'wine': Color(0xFF8A2D52),
  'cloud': Color(0xFFCFC8BD),
  'stone': Color(0xFF9A9186),
  'nut': Color(0xFF9C7A55),
  'slate': Color(0xFF5E6B7A),
  'graphite': Color(0xFF4A423B),
  'ink': Color(0xFF2E2924),
};

/// Палітра кольорів: сітка по 6 у рядку (відтінок по горизонталі, світлота по вертикалі).
class FinColorGrid extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onPick;
  const FinColorGrid({super.key, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final keys = kFinColors.keys.toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        for (var i = 0; i < keys.length; i += 6)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final k in keys.skip(i).take(6))
                // кружечок 40, зона дотику 48
                TapZone(
                  label: tr.finColorName(k),
                  onTap: () => onPick(k),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: kFinColors[k],
                      shape: BoxShape.circle,
                      border:
                          k == selected ? Border.all(color: AppColors.text, width: 3) : null,
                    ),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// Популярні значки для категорій і для рахунків (решта - в «Усі значки»).
const kFinPopularCategoryIcons = [
  'cart', 'food', 'home', 'car', 'health', 'hive', 'honey', 'sugar', 'gift', 'school', 'phone', 'other'
];
const kFinPopularAccountIcons = [
  'wallet', 'card', 'bank', 'savings', 'safe', 'coins', 'dollar', 'euro', 'invest', 'briefcase', 'phone_pay', 'other'
];

/// Кольори, що показуються одразу (решта - під «+»).
const kFinPopularColors = [
  'honey', 'coral', 'orange', 'green', 'teal', 'sky', 'blue', 'purple', 'pink'
];

/// Компактний вибір значка й кольору: 12 популярних значків, кнопка «Усі
/// значки» (з пошуком) і 9 популярних кольорів та «+». Обране завжди видно.
class FinStylePicker extends StatelessWidget {
  final String icon;
  final String color;
  final List<String> popularIcons;
  final ValueChanged<String> onIcon;
  final ValueChanged<String> onColor;
  const FinStylePicker({
    super.key,
    required this.icon,
    required this.color,
    required this.popularIcons,
    required this.onIcon,
    required this.onColor,
  });

  int get _total => kFinIconGroups.fold(0, (n, g) => n + g.length);

  Future<void> _allIcons(BuildContext context) async {
    final k = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (_) => _FinIconSheet(selected: icon, color: finColor(color)),
    );
    if (k != null) onIcon(k);
  }

  Future<void> _allColors(BuildContext context) async {
    final k = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          // невисокий екран: кольори не вміщуються у вікно - гортаються
          child: SingleChildScrollView(child: FinColorGrid(selected: color, onPick: (k) => Navigator.pop(ctx, k))),
        ),
      ),
    );
    if (k != null) onColor(k);
  }

  @override
  Widget build(BuildContext context) {
    // Обране, якого немає серед популярних, стає на місце останнього.
    final icons = [...popularIcons];
    if (!icons.contains(icon)) icons[icons.length - 1] = icon;
    final colors = [...kFinPopularColors];
    if (!colors.contains(color)) colors[colors.length - 1] = color;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(tr.icon, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        ),
        LayoutBuilder(builder: (context, c) {
          final d = ((c.maxWidth - 5 * 8) / 6).clamp(36.0, 48.0);
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in icons)
              Semantics(
                button: true,
                selected: k == icon,
                label: tr.finIconName(k),
                child: GestureDetector(
                key: ValueKey('fin-icon-$k'),
                onTap: () => onIcon(k),
                child: Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    color: k == icon ? finColor(color) : AppColors.typeBtn,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: finIconWidget(k,
                        size: 22, color: k == icon ? AppColors.bg : AppColors.textMuted),
                  ),
                ),
              )),
          ]);
        }),
        GestureDetector(
          key: const ValueKey('fin-icons-all'),
          onTap: () => _allIcons(context),
          behavior: HitTestBehavior.opaque,
          // зона дотику 48 заввишки
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(children: [
              Icon(TablerIcons.search, size: 18, color: AppColors.addObject),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr.finAllIcons(_total),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.addObject, fontSize: 14)),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(tr.color, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        ),
        LayoutBuilder(builder: (context, c) {
          final d = ((c.maxWidth - 9 * 6) / 10).clamp(28.0, 40.0);
          // кружечок d, зона дотику - уся клітинка ряду завширшки й 48 заввишки
          Widget zone(Key key, String label, bool sel, VoidCallback tap, Widget dot) => Expanded(
                child: Semantics(
                  button: true,
                  selected: sel,
                  label: label,
                  child: GestureDetector(
                    key: key,
                    behavior: HitTestBehavior.opaque,
                    onTap: tap,
                    child: SizedBox(height: 48, child: Center(child: dot)),
                  ),
                ),
              );
          return Row(children: [
            for (final k in colors)
              zone(ValueKey('fin-color-$k'), tr.finColorName(k), k == color, () => onColor(k),
                  Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(
                      color: kFinColors[k],
                      shape: BoxShape.circle,
                      border: k == color ? Border.all(color: AppColors.text, width: 3) : null,
                    ),
                  )),
            zone(const ValueKey('fin-colors-all'), tr.color, false, () => _allColors(context),
                Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(color: AppColors.typeBtn, shape: BoxShape.circle),
                  child: Icon(TablerIcons.plus, size: 18, color: AppColors.textMuted),
                )),
          ]);
        }),
      ]),
    );
  }
}

class _FinIconSheet extends StatefulWidget {
  final String selected;
  final Color color;
  const _FinIconSheet({required this.selected, required this.color});

  @override
  State<_FinIconSheet> createState() => _FinIconSheetState();
}

class _FinIconSheetState extends State<_FinIconSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final names = tr.finIconGroups;
    final q = _q.trim().toLowerCase();
    final groups = <Widget>[];
    for (var g = 0; g < kFinIconGroups.length; g++) {
      final title = g < names.length ? names[g] : '';
      final byGroup = q.isNotEmpty && title.toLowerCase().contains(q);
      final keys = [
        for (final k in kFinIconGroups[g].keys)
          if (q.isEmpty || byGroup || k.contains(q)) k
      ];
      if (keys.isEmpty) continue;
      groups.add(Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 8),
        child: Text(title, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
      ));
      groups.add(Wrap(spacing: 10, runSpacing: 10, children: [
        for (final k in keys)
          Semantics(
            button: true,
            label: tr.finIconName(k),
            child: GestureDetector(
            onTap: () => Navigator.pop(context, k),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: k == widget.selected ? widget.color : AppColors.typeBtn,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: finIconWidget(k,
                    size: 24,
                    color: k == widget.selected ? AppColors.bg : AppColors.textMuted),
              ),
            ),
          )),
      ]));
    }
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: TextField(
                key: const ValueKey('fin-icons-search'),
                onChanged: (v) => setState(() => _q = v),
                style: TextStyle(color: AppColors.text, fontSize: 16),
                decoration: InputDecoration(
                    hintText: tr.searchHint, prefixIcon: const Icon(TablerIcons.search)),
              ),
            ),
            Expanded(
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: groups),
            ),
          ]),
        ),
      ),
    );
  }
}

Color finColor(String key) => kFinColors[key] ?? kFinColors['honey']!;

/// Назва для запису без категорії - прихід, внесений прямо на складі.
String get kFinStockCategoryName => tr.finFromStock;

/// Сума до копійок; залишок дробової похибки (−0,0001) - рівно 0, щоб не
/// показувати «−0 ₴» чи «+0 ₴».
double cents(double v) {
  final r = (v * 100).round() / 100;
  return r == 0 ? 0.0 : r;
}

/// Колір суми зі знаком: нуль - звичайний (ні добре, ні погано).
Color finSignColor(double v, Color plus, Color minus) {
  final c = cents(v);
  return c == 0 ? AppColors.text : (c > 0 ? plus : minus);
}

/// «+12 ₴» / «−12 ₴»; нуль - просто «0 ₴», без знака.
String signedUah(double v, {required bool plus}) =>
    cents(v) == 0 ? uah(0) : '${plus ? '+' : '−'}${uah(v.abs())}';

/// Сума зі своїм знаком: «+12 ₴», «−12 ₴», «0 ₴».
String netUah(double v) => '${cents(v) > 0 ? '+' : ''}${uah(v)}';

/// Гроші з пропусками між тисячами: 12500 -> «12 500 ₴».
String uah(double value) => money(value, kFinUah);

/// Сума в валюті [currency]: «1 250,50 \$». Між числом і знаком - нерозривний пробіл.
String money(double value, String currency) {
  final v = cents(value);
  final s = formatMoney(v.abs());
  final parts = s.split(',');
  final whole = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(' ');
    buf.write(whole[i]);
  }
  final sign = v < 0 ? '−' : '';
  return '$sign$buf${parts.length > 1 ? ',${parts[1]}' : ''}\u00A0${currencySymbol(currency)}';
}

/// Знак валюти: ₴, $, €; інші - кодом.
String currencySymbol(String code) => switch (code) {
      'UAH' => '₴',
      'USD' => '\$',
      'EUR' => '€',
      _ => code,
    };

String finMonthTitle(DateTime d) => '${tr.monthNames[d.month]} ${d.year}';

String finDay(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';

/// Кружок із значком категорії.
class FinBadge extends StatelessWidget {
  final String icon;
  final String color;
  final double size;
  const FinBadge({super.key, required this.icon, required this.color, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: finColor(color), shape: BoxShape.circle),
        child: Center(
            child: finIconWidget(icon, size: size * 0.55, color: const Color(0xFF1D1611))),
      );
}

/// Перемикач з двох половинок («Витрати | Дохід», «Вручну | З чека»).
class FinSegment extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// Найдовше слово не вміщується у свою частку (великий шрифт, вузьке вікно) -
  /// варіанти один під одним, а не розірване слово. Фінансові підписи короткі й
  /// вміщуються - там вимкнено, щоб висота екранів не мінялась.
  final bool stackIfTight;

  /// Обгортка частки [i] (урок: ціль - сама частка).
  final Widget Function(int i, Widget part)? decorate;
  const FinSegment(
      {super.key,
      required this.labels,
      required this.selected,
      required this.onChanged,
      this.stackIfTight = false,
      this.decorate});

  TextStyle _style(bool on) => TextStyle(
        color: on ? AppColors.bg : AppColors.textMuted,
        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
        fontSize: 14.5,
      );

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: AppColors.darkBtn, borderRadius: BorderRadius.circular(24)),
        child: LayoutBuilder(builder: (context, box) {
          Widget seg(int i) => (decorate ?? (_, w) => w)(i, GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                // 44 - зона дотику перемикача (була 38); великий шрифт - росте
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? AppColors.create : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(labels[i], textAlign: TextAlign.center, style: _style(i == selected)),
                ),
              ));
          final cell = box.maxWidth / labels.length - 8;
          final widest = labels.map((l) => widestWordOf(context, l, _style(true))).fold(0.0, math.max);
          if (stackIfTight && box.maxWidth.isFinite && widest > cell) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < labels.length; i++) seg(i),
            ]);
          }
          return Row(children: [
            for (var i = 0; i < labels.length; i++) Expanded(child: seg(i)),
          ]);
        }),
      );
}

/// Підпис суми операції: витрата червоно-теракотова з «−», дохід зелений з «+».
Color finAmountColor(FinEntry e) =>
    e.cancelled ? AppColors.textMuted : (e.isExpense ? AppColors.text : AppColors.grass);

