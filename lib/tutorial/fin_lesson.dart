import '../screens/fin_add_screen.dart' show FinDraft;

/// Форми уроку «Фінанси»: місце над кнопкою внизу. Картка пасічника стоїть на рівні кнопки «+»
/// інших екранів - вище за «Створити» / «Додати»; без цього місця між ними визирали б обрізки форми.
const kLessonButtonGap = 40.0;

/// Знімок пісочниці (`Repository.dumpAll`).
typedef SandboxDump = Map<String, List<Map<String, Object?>>>;

/// Урок «Фінанси»: зроблене в ньому - щоб «Назад» скасував запис і знову відкрив заповнену
/// форму. Екрани «Рахунки» й «Категорії» в уроці відкриваються по кілька разів, тож пам'ять -
/// спільна, а не в самому екрані.
abstract final class FinLesson {
  /// Суми з реплік: на рахунку, дохід, витрата. Інших урок не приймає - підсумок («Лишилось 2500»)
  /// рахується з них.
  static const start = 1000.0, income = 2000.0, expense = 500.0;

  /// Рахунок: пісочниця перед «Створити» й вписана сума (назва завжди з репліки).
  static ({SandboxDump before, String sum})? account;

  /// Категорія: пісочниця перед «Створити».
  static SandboxDump? category;

  /// Записані дохід і витрата (за порядком).
  static final ops = <({Future<SandboxDump> before, FinDraft draft})>[];

  static void reset() {
    account = null;
    category = null;
    ops.clear();
  }

  /// Те, що просить репліка (без різниці великих і малих).
  static bool same(String typed, String want) => typed.trim().toLowerCase() == want.toLowerCase();

  /// Вписане ще може стати тим, що просить репліка (людина дописує).
  static bool begins(String typed, String want) => want.toLowerCase().startsWith(typed.trim().toLowerCase());
}
