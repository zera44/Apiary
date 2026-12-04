Малюнки пасічника для режиму навчання (автор — власник застосунку).

- beekeeper.pdf — на повний зріст, махає рукою (→ assets/guide/beekeeper.webp)
- beekeeper_honey_frame.pdf — по пояс, тримає рамку з медом (→ assets/guide/beekeeper_honey_frame.webp)
- beekeeper_bust.pdf — по пояс, руки на рамці (у застосунку поки не використовується)

Ведмедик (у застосунку — WebP до 600 px):
- bear_surprised_mess.pdf — розгублений серед безладу (порожній список пасік)
- bear.pdf, bear_bust_laptop.pdf, bear_bust_abacus.pdf, bear_bust_honey_frame.pdf —
  поки не використовуються (у застосунок не вкладені)

Зроблено з PDF: прозорий фон, обрізано по краях; у застосунку — WebP без
втрат (удвічі менше за PNG, вигляд той самий).

Вулик-поштомат: hive_mailbox.pdf (→ assets/guide/hive_mailbox.webp) — праворуч на
головному екрані, коли є важливі повідомлення (з червоним значком);
hive_mailbox_empty.pdf (→ hive_mailbox_empty.webp) — коли пошти немає. Обрізані в
одному кадрі, щоб вулик не зсувався при зміні.

- beekeeper_bust_4_hands_nohive.pdf (→ assets/guide/beekeeper_nohive.webp) — урок «Базові
  поняття»: порожня карта, «Додай нові через «Редагувати»».
- beekeeper_bust_4_hands.pdf (→ assets/guide/beekeeper_hands.webp) — урок: пасічник спирається
  на «стійку», коли кнопки «Редагувати» немає (редагування, вибір шаблону).

- beekeeper_bust_14_pills.pdf (→ assets/guide/beekeeper_pills.webp) — урок: «Хочеш, я тебе навчу
  магії?» (пасічник із бджолами-пігулками).

- beekeeper_bust_13_stung_nohive.pdf (→ assets/guide/beekeeper_stung.webp) — урок: покусаний
  пасічник по пояс, спирається на «Далі» в огляді меню навігації.

- beekeeper_bust_16_laptop.pdf (→ assets/guide/beekeeper_laptop.webp) — урок: пасічник за
  ноутбуком, крок «Склад» в огляді меню навігації.

- beekeeper_bust_8_newspaper.pdf (→ assets/guide/beekeeper_newspaper.webp) — урок: пасічник із
  газетою (раніше - крок «Історія» в огляді меню; розділ «Історія» сховано).

- beekeeper_bust_9_templates.pdf (→ assets/guide/beekeeper_templates.webp) — урок: пасічник із
  шаблонами, крок «Налаштування» в огляді меню навігації.

- beekeeper_bust_17_professor.pdf (→ assets/guide/beekeeper_professor.webp) — урок: пасічник-
  професор, крок «Навчання» в огляді меню навігації.

- beekeeper_bust_18_mailbox_bee.pdf (→ assets/guide/beekeeper_mailbox_bee.webp) — урок: пасічник
  із поштовою скринькою й бджолою, крок «Зворотний зв'язок» в огляді меню навігації.

Уроки «Групи і параметри обходу» й «Налаштування (шаблони і параметри)» (lib/tutorial/lessons.dart),
малюнки з ТЗ у масштабі beekeeper_on_toggle.webp (позиція — за головою пасічника):
- beekeeper_blueprint.webp — пасічник із кресленням (створення параметра / шаблону);
- beekeeper_scheming.webp — «задумує» назву параметра;
- beekeeper_surprised.webp — здивований (нова група, фінал уроку);
- beekeeper_thinking.webp — замислений (назва групи «Обходи»);

Огляд меню навігації (lib/ui/app_drawer.dart, `kTourPics`): кожен пункт - свій малюнок
у репліці внизу меню (порядок: Мої пасіки, Склад, Фінанси, QR-код, ШІ-помічник, Навчання, Налаштування,
Зворотний зв'язок): Мої пасіки - beekeeper_on_toggle, Склад - beekeeper_laptop, Фінанси -
beekeeper_scheming, QR-код - beekeeper_blueprint, ШІ-помічник -
bear_on_toggle, Навчання - beekeeper_professor, Налаштування - beekeeper_templates, Зворотний
зв'язок - beekeeper_mailbox_bee.

Огляд меню показує лише пункти встановлених модулів (склад, фінанси, QR-код, ШІ-помічник);
огляд модулів у «Базових поняттях» (lib/ui/modules_intro.dart) - картки по одному модулю.

Уроки-екскурсії (lib/tutorial/guided_lessons.dart) беруть малюнки з `LessonPic`
(lib/tutorial/lesson.dart): laptop, newspaper, professor, templates, stung, honeyFrame,
mailbox, bear, robot - у тому ж масштабі, що й пасічник на перемикачі.
