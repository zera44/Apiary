# Помічник «Пасічник» — посередник

Застосунок → ця функція → Anthropic API (модель `claude-haiku-5-5`).
Ключ Anthropic лежить **лише** в секретах Supabase; у застосунку його немає.

| Файл | Що в ньому |
|---|---|
| `index.ts` | прийом запиту, перевірки, виклик моделі, журнал (лише числа) |
| `access.ts` | хто може звертатися (вхід Supabase) і денний ліміт запитів на людину |
| `config.ts` | модель, ліміт 6 кроків, розміри |
| `prompt.ts` | характер, межі порад, опис застосунку й екранів (системний промпт) |
| `tools.ts` | опис інструментів для моделі (виконує їх телефон) |

Перевірка без Supabase: `node --test supabase/tests/assistant*.test.ts`
(у GitHub — процес «Supabase»).

## Як підключити (для кожного проєкту окремо)

Функція пускає лише людину, яка увійшла в застосунок (токен входу Supabase
**цього ж проєкту**). Тому її розгортають у **кожному** проєкті: у
`vulyk-test` — для тестових збірок гілок, у `vulyk-prod` — для релізу. Кроки
однакові.

### 1. Ключ Anthropic

1. https://platform.claude.com → зареєструватися, поповнити баланс.
2. **Settings → Limits**: поставити ліміт витрат (на тест — $5 на місяць).
3. **API Keys → Create Key** → скопіювати ключ (`sk-ant-…`, показується один раз).

### 2. Міграція ліміту

Supabase → **SQL Editor** → вставити вміст
`supabase/migrations/20261113000200_assistant_usage.sql` → **Run**. Це
таблиця й функція `assistant_hit` (лічильник запитів на людину за добу).
**Застосувати до розгортання функції** (інакше вона відповідатиме «зайнято»).

### 3. Секрети Supabase

https://supabase.com/dashboard → проєкт → **Edge Functions → Secrets** →
**Add new secret** (`SUPABASE_URL`, `SUPABASE_ANON_KEY` і
`SUPABASE_SERVICE_ROLE_KEY` Supabase додає функціям сам):

| Name | Value |
|---|---|
| `ANTHROPIC_API_KEY` | ключ із кроку 1 |
| `ASSISTANT_DAILY_LIMIT` | не обов'язково: запитів на людину за добу (типово `200`; 1…10000) |
| `ASSISTANT_CLIENT_CHOICE` | не обов'язково: `off` — застосунок не вибирає модель |
| `ASSISTANT_LOG_USERS` | не обов'язково: id акаунтів (Supabase → Authentication → Users → *User UID*, через кому), чиї запити до помічника записуються в таблицю `assistant_requests`. Типово порожньо: не записується нічого |
| `ASSISTANT_MODEL` | не обов'язково: `haiku` (типово) або `sonnet` |
| `ASSISTANT_EFFORT` | не обов'язково: `low`, `medium` (типово), `high`, `xhigh`, `max` |

### 4. Розгорнути функцію

**Через сайт:** Edge Functions → **Deploy a new function → Via Editor** →
назва `assistant` → додати п'ять файлів із цієї папки (`index.ts`,
`access.ts`, `config.ts`, `prompt.ts`, `tools.ts`) з тим самим вмістом →
**Deploy**. Потім у налаштуваннях функції (**Details**) вимкнути
**Enforce JWT Verification** — вхід і ліміт перевіряє сама функція (`access.ts`).

**Або командою** (якщо встановлено Supabase CLI):

```bash
supabase functions deploy assistant --no-verify-jwt --project-ref <ref проєкту>
```

Адреса функції: `https://<ref проєкту>.supabase.co/functions/v1/assistant`.

Після кожної зміни файлів цієї папки функцію треба розгорнути знову.

### 5. Секрети GitHub

https://github.com/zera44/Apiary → **Settings → Secrets and variables →
Actions → New repository secret**:

| Name | Value |
|---|---|
| `APIARY_ASSISTANT_URL` | адреса функції в `vulyk-test` (для тестових збірок гілок) |
| `APIARY_ASSISTANT_URL_PROD` | адреса функції в `vulyk-prod` (для релізу з `main`) |

Ключів доступу в APK немає: застосунок надсилає токен входу людини.
Реліз із `main` — теж з помічником, але **тимчасово**
(`ASSISTANT_IN_RELEASE: 'true'` у `.github/workflows/build.yml`, поки в
Anthropic ліміт $5): перед публікацією в Google Play поставити `'false'`
(docs/REMINDERS.md, розділ 4, п. 6).

Без адреси (для релізу — без `APIARY_ASSISTANT_URL_PROD`) застосунок
працює з demo-моделлю (заготовлені відповіді, без сервера).

### Перевірка

Потрібен токен входу (його має лише застосунок після входу Google). Без
нього або з чужим:

```bash
curl -s https://<ref>.supabase.co/functions/v1/assistant -H "content-type: application/json" -d "{\"messages\":[{\"role\":\"user\",\"content\":\"Привіт\"}]}"
```

Має повернути `{"error":"unauthorized"}`. З дійсним
`-H "Authorization: Bearer <токен входу>"` — `{"content":[…],"stop_reason":"end_turn",…}`.

## Ліміт на людину

Кожен запит (крок моделі чи пошук у книгах) зараховується людині в таблиці
`assistant_usage`; понад `ASSISTANT_DAILY_LIMIT` за добу (UTC) функція
відповідає `429 {"error":"daily_limit"}`, застосунок показує «Денний ліміт
вичерпано». Лічильник — лише на сервері: обійти його з телефона не можна.
Не вдалося перевірити (база недоступна) — `503`, застосунок повторить
пізніше. Анонімні входи Supabase не пускаються.

Без інтернету застосунок працює як раніше; повідомлення помічнику
чекає в черзі й відправляється, коли зв'язок повернеться (токен входу
зберігається на телефоні).

## Модель і глибина міркувань — перемикач без коду

Supabase → Edge Functions → **Secrets**: змінити (або додати) секрет — і
наступне ж повідомлення піде вже з новим налаштуванням. Нічого
перезбирати й розгортати не треба.

| Секрет | Значення | Що дає |
|---|---|---|
| `ASSISTANT_MODEL` | `haiku` (типово) | швидко й найдешевше (~$0.001 за повідомлення) |
| | `sonnet` | кмітливіший, приблизно у 20 разів дорожчий (~$0.02 за повідомлення); якщо його запобіжники відмовлять, Anthropic сам повторить запит іншою моделлю |
| `ASSISTANT_EFFORT` | `low` / `medium` (типово) / `high` / `xhigh` / `max` | глибина міркувань: вище — точніше на складних проханнях, але довше чекати й більше вихідних токенів |

Невідоме значення (описка) — береться типове, помічник не ламається.
Що реально витрачається — у журналі функції: `model`, `effort`,
`input_tokens`, `output_tokens`, `cache_read_input_tokens`.

Після зміни моделі краще почати в чаті «Нову розмову».

## Журнал

Supabase → Edge Functions → `assistant` → **Logs**: рядки на кшталт
`{"fn":"assistant","result":"ok","steps":1,"input_tokens":…,"output_tokens":…,"cache_read_input_tokens":…}`.
Тексту розмов там немає.

## Відповіді функції

| Код | Тіло | Що робить застосунок |
|---|---|---|
| 200 | `content`, `stop_reason`, `steps_left` | показує відповідь або виконує інструменти |
| 401 | `unauthorized` | «Увійдіть через Google» (токен свіжий беруть один раз і повторюють) |
| 429 | `daily_limit` | «Денний ліміт вичерпано», без повторів |
| 400 / 413 | причина | помилка застосунку (не повторювати) |
| 422 | `step_limit` | «спитайте простіше» |
| 503 | `busy`, `retry: true` | черга, повтор пізніше |
| 500 | `not_configured` | на сервері немає ключа |

## Автоматичні перевірки

Фейкова модель із заготовленими викликами інструментів — ані Anthropic, ані
Supabase не потрібні (і нічого не коштують). Запускаються в GitHub:

* процес **«Помічник»** (`.github/workflows/assistant.yml`) — при кожному
  push у `assistant` / `main` і в PR, якщо змінено щось помічника;
* повна збірка **«Build»** — усі тести застосунку й посередника перед APK;
* **«Supabase»** — посередник разом з іншими функціями сервера.

| Сценарій | Де перевіряється |
|---|---|
| навігація («відкрий склад») | `test/assistant_scenarios_test.dart`, `test/assistant_tools_test.dart`, `test/assistant_chat_test.dart` (диспетчер усіх 19 екранів) |
| пошук (вулики, історія, склад, фінанси) | `test/assistant_scenarios_test.dart`, `test/assistant_tools_test.dart` |
| запис із «Так» / з «Ні», виправлення в картці | `test/assistant_scenarios_test.dart`, `test/assistant_tools_test.dart`, `test/assistant_chat_test.dart` |
| «Скасувати» | ті самі |
| черга: офлайн → онлайн, по порядку | `test/assistant_scenarios_test.dart`, `test/assistant_queue_test.dart` |
| перезапуск із непорожньою чергою | ті самі |
| повтор після збою, «не надіслано» після 5 | ті самі |
| видалення з черги | ті самі + `test/assistant_chat_test.dart` |
| відповідь із черги не відкриває екран сама | ті самі |
| записи з черги — картка чекає в чаті | `test/assistant_queue_test.dart` |
| зупинка після 6 кроків | `test/assistant_scenarios_test.dart`, `test/assistant_model_test.dart`, `supabase/tests/assistant.test.ts` |
| неправильний тестовий код — відмова сервера | `test/assistant_scenarios_test.dart`, `supabase/tests/assistant.test.ts` |
| голос, читання вголос | `test/assistant_voice_test.dart` |
| промпт і опис інструментів (назви збігаються з застосунком) | `supabase/tests/assistant_prompt.test.ts`, `supabase/tests/assistant_tools.test.ts`, `test/assistant_tools_test.dart` |

Локально: `flutter test test/assistant_*_test.dart` і
`node --test supabase/tests/assistant*.test.ts`.

## Лічильник перемикань (для адміна)

Коли система сама змінює, хто відповідає (Ведмедик → Пасічник → Робопасічник
або Пасічник → Ведмедик), посередник додає +1 у `assistant_switches` (доба, вид, «з», «на» і ID користувача; без розмов). Дивитися в SQL-редакторі Supabase:

```sql
select * from assistant_switch_stats('day');    -- за добами
select * from assistant_switch_stats('week');   -- за тижнями
select * from assistant_switch_stats('month');  -- за місяцями
```

Колонки: період, ID користувача, вид (`escalate` / `route`), з кого, на кого, кількість,
усього запитів людини за період і частка перемикань, %.

Окремо рахуємо, скільки відповідей дала кожна модель кожній людині
(`assistant_model_usage`; відповідає та, що відповіла після можливого
перемикання):

```sql
select * from assistant_model_stats('week');  -- період, ID, haiku, sonnet, opus, разом
```

## Журнал запитів (що люди просять у помічника)

Щоб зрозуміти, які запити можна обробляти без ШІ, функція може записувати
**лише час і текст** запитання: без id людини, пошти, пристрою й відповіді.

1. SQL Editor → вставити `supabase/migrations/20261203000100_assistant_requests.sql` → Run.
2. Секрет `ASSISTANT_LOG_USERS` = ваш *User UID* (кілька id - через кому), розгорнути функцію знову.
3. Дивитись: Table Editor → `assistant_requests` (колонки `at`, `text`). Застосунок і користувачі доступу
   до таблиці не мають.

Пишеться лише нове запитання людини (не кроки циклу інструментів) і не більше 2000 символів. Порожній секрет
вимикає запис. **Записувати чужі запити можна лише з відома людей**: додайте їх у політику
конфіденційності (`privacy/index.html`) і скажіть тестувальникам, що саме зберігається.
Таблиця не чиститься сама: старе видаляйте вручну (`delete from public.assistant_requests where at < now() - interval '90 days'`).
