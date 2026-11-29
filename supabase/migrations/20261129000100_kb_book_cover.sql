-- Обкладинка книги для адмінки (вкладка «Книги»): маленьке JPEG-зображення
-- (до ~360 px) як data URL. Помічник її не бачить і в пошуку не використовує.
alter table public.kb_books
  add column if not exists cover text
  check (cover is null or (cover like 'data:image/jpeg;base64,%' and length(cover) <= 400000));
