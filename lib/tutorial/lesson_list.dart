import '../l10n/l10n.dart';
import '../logic/app_part.dart';
import 'auto_lessons.dart';
import 'lessons.dart';

/// Один урок у «Навчанні»: назва, малюнок і скільки триває.
typedef LessonEntry = ({String id, String title, String image, int minutes});

const _minutes = {'basics': 1, 'inspect': 2, 'params': 2, 'templates': 3, 'settings': 2, 'stats': 2};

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
  return (id: id, title: title, image: image, minutes: _minutes[id] ?? 1);
}

/// Уроки частини застосунку: [main] - по порядку, з кнопкою «Почати» на першому непройденому; [more] - решта,
/// за «Ще уроки». Уроків вимкнених модулів немає.
({List<String> main, List<String> more}) lessonPlan(AppPart part) {
  final (main, more) = switch (part) {
    AppPart.rounds => (['basics', 'inspect', 'params', 'qr'], ['apiaries', 'templates']),
    AppPart.stock => (['stock', 'stock_item'], ['inventory']),
    AppPart.fin => (['finance', 'stats'], ['accounts', 'categories']),
  };
  return (
    main: [for (final id in main) if (lessonAvailable(id)) id],
    more: [for (final id in [...more, 'settings', 'assistant', 'feedback']) if (lessonAvailable(id)) id],
  );
}
