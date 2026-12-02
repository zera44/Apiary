-- Журнал запитів до помічника: лише час і текст, без ідентифікатора людини,
-- пошти чи пристрою. Пише функція assistant і лише для акаунтів, перелічених
-- у секреті ASSISTANT_LOG_USERS (типово - нікого). Читати - у Table Editor
-- Supabase (службова роль); застосунок і будь-які користувачі доступу не мають.
-- Застосувати ДО розгортання функції (інакше запис просто не вдасться: на
-- відповідь помічника це не впливає).

create table if not exists public.assistant_requests (
  at timestamptz not null default now(),
  text text not null check (length(text) between 1 and 2000)
);
create index if not exists assistant_requests_at on public.assistant_requests (at desc);

alter table public.assistant_requests enable row level security;
revoke all on public.assistant_requests from public, anon, authenticated;
