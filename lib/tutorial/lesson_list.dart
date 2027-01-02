import '../l10n/l10n.dart';
import '../logic/app_part.dart';
import 'auto_lessons.dart';
import 'lessons.dart';

/// Один урок: назва й малюнок.
typedef LessonEntry = ({String id, String title, String image});

LessonEntry lessonEntry(String id) {
  final (String title, String image) = switch (id) {
    'basics' => (tr.lessonBasics, 'assets/guide/beekeeper.webp'),
    'inspect' => (tr.lessonInspect, 'assets/guide/beekeeper_laptop.webp'),
    _ => () {
        final g = guidedLessonById(id);
        if (g != null) return (g.title(), g.image);
        final d = kLessons.firstWhere((d) => d.id == id);
        return (d.title, d.image);
      }(),
  };
  return (id: id, title: title, image: image);
}

/// Екран із кнопкою «?»: вона показує уроки саме цього екрана. Окремого списку всіх уроків немає.
enum LessonPlace {
  map(['basics', 'round', 'inspect', 'params', 'qr', 'templates']),
  apiaries(['basics', 'apiaries']),
  qr(['qr']),
  stock(['stock', 'stock_item', 'inventory']),
  finance(['finance', 'accounts', 'categories', 'stats']),
  accounts(['accounts']),
  categories(['categories']),
  stats(['stats']),
  settings(['settings']),
  templates(['templates']),
  assistant(['assistant']),
  feedback(['feedback']);

  final List<String> _all;
  const LessonPlace(this._all);

  /// Уроки по порядку; уроків вимкнених модулів немає.
  List<String> get lessons => [for (final id in _all) if (lessonAvailable(id)) id];

  /// Головний екран частини застосунку.
  static LessonPlace of(AppPart p) => switch (p) {
        AppPart.rounds => map,
        AppPart.stock => stock,
        AppPart.fin => finance,
      };
}
