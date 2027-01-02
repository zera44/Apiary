-- Права помічника вирішує власник: окремо склад, фінанси, зміна карти, видалення вуликів.
--
-- Досі був один дозвіл «Також склад і фінанси», а карту міняв і вулики видаляв кожен помічник. Наявні помічники
-- лишаються з тим, що мали: фінанси - де був склад, карта й видалення - дозволені. Старі версії застосунку
-- працюють далі: свої запити вони надсилають, як і раніше (stock_access - склад разом із фінансами).

do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'apiary_members' and column_name = 'fin_access') then
    alter table public.apiary_members
      add column fin_access integer not null default 0 check (fin_access in (0, 1)),
      add column map_access integer not null default 1 check (map_access in (0, 1)),
      add column delete_access integer not null default 1 check (delete_access in (0, 1));
    -- час зміни - новий: телефон помічника забере рядок із новими правами
    update public.apiary_members set fin_access = stock_access, updated_at = extract(epoch from now())
      where deleted = 0 and stock_access = 1;
  end if;
end
$$;

-- NULL - запрошення зі старої версії: фінанси як склад, карта й видалення дозволені
alter table public.invitations
  add column if not exists fin_access integer check (fin_access in (0, 1)),
  add column if not exists map_access integer check (map_access in (0, 1)),
  add column if not exists delete_access integer check (delete_access in (0, 1));
alter table public.invite_links
  add column if not exists fin_access integer check (fin_access in (0, 1)),
  add column if not exists map_access integer check (map_access in (0, 1)),
  add column if not exists delete_access integer check (delete_access in (0, 1));

-- ── хто що може ─────────────────────────────────────────────────────────
create or replace function public.can_fin(owner uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select owner = auth.uid() or exists (
    select 1 from public.apiary_members m
    where m.user_id = auth.uid() and m.owner_id = owner and m.deleted = 0 and m.fin_access = 1)
$$;

-- Помічник власника [owner] на пасіці [apiary] має дозвіл [p_right] ('map' чи 'delete').
create or replace function public.helper_right(owner uuid, apiary text, p_right text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.apiary_members m
    where m.user_id = auth.uid() and m.owner_id = owner and m.deleted = 0
      and (m.apiary_id is null or m.apiary_id = apiary)
      and case p_right when 'map' then m.map_access when 'delete' then m.delete_access else 0 end = 1)
$$;

do $$
declare
  t text;
begin
  foreach t in array array['fin_categories', 'fin_ops', 'fin_lines', 'fin_accounts', 'fin_transfers']
  loop
    execute format('alter policy read on public.%I using (public.can_fin(owner_id))', t);
    execute format('alter policy add on public.%I with check (public.can_fin(owner_id))', t);
    execute format('alter policy change on public.%I using (public.can_fin(owner_id)) '
                   'with check (public.can_fin(owner_id))', t);
  end loop;
end
$$;

-- Вулики на чужій карті: поставити, пересунути, перейменувати чи змінити вигляд - з дозволом на карту, прибрати
-- (видалити, в архів) вулик із записами - з дозволом на видалення. Огляди, нотатки й наліпки - інші таблиці, їх це не стосується.
create or replace function public.trg_helper_rights() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  n jsonb;
  o jsonb;
  c text;
begin
  if me is null or new.owner_id is null or new.owner_id = me then
    return new; -- сервер або власник
  end if;
  if tg_op = 'INSERT' then
    -- телефон надсилає зміни як «додати або оновити»: наявний вулик перевірить гілка нижче
    if exists (select 1 from public.elements e where e.id = new.id) then
      return new;
    end if;
    if not public.helper_right(new.owner_id, new.apiary_id, 'map') then
      raise exception 'власник не дозволив змінювати карту' using errcode = '42501';
    end if;
    return new;
  end if;
  if (new.deleted = 1 and old.deleted = 0) or (new.archived = 1 and old.archived = 0) then
    -- вулик без жодного запису (щойно поставили не там) прибирає й той, кому можна змінювати карту
    if not public.helper_right(new.owner_id, new.apiary_id, 'delete') and not (
        public.helper_right(new.owner_id, new.apiary_id, 'map')
        and not exists (select 1 from public.parameter_records r
                        where r.deleted = 0 and (r.element_id = old.id or r.group_id = old.group_id))
        and not exists (select 1 from public.hive_notes h
                        where h.deleted = 0 and (h.element_id = old.id or h.group_id = old.group_id))) then
      raise exception 'власник не дозволив видаляти вулики' using errcode = '42501';
    end if;
  end if;
  n := to_jsonb(new);
  o := to_jsonb(old);
  foreach c in array array['x', 'y', 'type', 'label', 'rotation', 'group_id', 'variant', 'icon', 'color', 'apiary_id'] loop
    if (n -> c) is distinct from (o -> c) and not public.helper_right(new.owner_id, old.apiary_id, 'map') then
      raise exception 'власник не дозволив змінювати карту' using errcode = '42501';
    end if;
  end loop;
  return new;
end
$$;
drop trigger if exists t25_rights on public.elements;
create trigger t25_rights before insert or update on public.elements
  for each row execute function public.trg_helper_rights();

-- ── видати й змінити права ──────────────────────────────────────────────
create or replace function public.set_member_rights(
  p_id text, p_stock boolean, p_fin boolean, p_map boolean, p_delete boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.apiary_members
    set stock_access = p_stock::int, fin_access = p_fin::int, map_access = p_map::int, delete_access = p_delete::int,
        updated_at = extract(epoch from now())
    where id = p_id and owner_id = auth.uid() and deleted = 0;
  if not found then
    raise exception 'чужий помічник' using errcode = '42501';
  end if;
end
$$;

-- стара версія застосунку: один перемикач на склад і фінанси разом
create or replace function public.set_member_stock_access(p_id text, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.apiary_members
    set stock_access = p_on::int, fin_access = p_on::int, updated_at = extract(epoch from now())
    where id = p_id and owner_id = auth.uid() and deleted = 0;
  if not found then
    raise exception 'чужий помічник' using errcode = '42501';
  end if;
end
$$;

-- Записати помічника з правами запрошення. Повторне запрошення прав не забирає - лише додає.
create or replace function public.add_member(
  p_owner uuid, p_apiary text, p_stock integer, p_fin integer, p_map integer, p_delete integer) returns void
language plpgsql security definer set search_path = public as $$
declare
  stamp double precision := extract(epoch from now());
begin
  insert into public.apiary_members as m
    (owner_id, apiary_id, user_id, email, stock_access, fin_access, map_access, delete_access, updated_at)
  values (p_owner, p_apiary, auth.uid(), public.my_email(), p_stock, coalesce(p_fin, p_stock), coalesce(p_map, 1),
          coalesce(p_delete, 1), stamp)
  on conflict (owner_id, (coalesce(apiary_id, '')), user_id) do update
    set deleted = 0,
        email = excluded.email,
        stock_access = greatest(case when m.deleted = 1 then 0 else m.stock_access end, excluded.stock_access),
        fin_access = greatest(case when m.deleted = 1 then 0 else m.fin_access end, excluded.fin_access),
        map_access = greatest(case when m.deleted = 1 then 0 else m.map_access end, excluded.map_access),
        delete_access = greatest(case when m.deleted = 1 then 0 else m.delete_access end, excluded.delete_access),
        updated_at = stamp;
end
$$;

create or replace function public.respond_invitation(p_id text, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  inv public.invitations;
  me uuid := auth.uid();
  a text;
begin
  select * into inv from public.invitations where id = p_id for update;
  if inv.id is null or me is null or public.my_email() = '' or inv.to_email <> public.my_email() then
    raise exception 'чуже запрошення' using errcode = '42501';
  end if;
  if inv.status <> 'pending' then
    raise exception 'на запрошення вже відповіли' using errcode = '22023';
  end if;
  update public.invitations
    set status = case when p_accept then 'accepted' else 'declined' end, updated_at = extract(epoch from now())
    where id = p_id;
  if not p_accept then
    return;
  end if;
  foreach a in array coalesce(inv.apiary_ids, array[null::text]) loop
    -- пасіку, яку тим часом видалили чи віддали, - пропускаємо
    if a is not null and not exists (
        select 1 from public.apiaries p
        where p.id = a and p.owner_id = inv.from_user_id and p.deleted = 0) then
      continue;
    end if;
    perform public.add_member(inv.from_user_id, a, inv.stock_access, inv.fin_access, inv.map_access, inv.delete_access);
  end loop;
end
$$;

-- Посилання з правами; стара версія викликає create_invite_link(text[], boolean) - вона лишається.
create or replace function public.create_invite_link_rights(
  p_apiary_ids text[], p_stock boolean, p_fin boolean, p_map boolean, p_delete boolean) returns text
language plpgsql security definer set search_path = public as $$
declare
  t text := public.create_invite_link(p_apiary_ids, p_stock);
begin
  update public.invite_links
    set fin_access = p_fin::int, map_access = p_map::int, delete_access = p_delete::int
    where token = t and owner_id = auth.uid();
  return t;
end
$$;

create or replace function public.accept_invite_link(p_token text) returns json
language plpgsql security definer set search_path = public as $$
declare
  l public.invite_links;
  me uuid := auth.uid();
  a text;
  owner_email text;
begin
  if me is null then
    raise exception 'потрібен вхід' using errcode = '42501';
  end if;
  select * into l from public.invite_links where token = p_token for update;
  if l.token is null then
    raise exception 'посилання не знайдено' using errcode = 'P0002';
  end if;
  select coalesce(p.email, '') into owner_email from public.profiles p where p.id = l.owner_id;
  if l.used_by = me then
    return json_build_object('owner_email', owner_email, 'apiary_names', l.apiary_names);
  end if;
  if l.owner_id = me then
    raise exception 'це ваше власне посилання' using errcode = '22023';
  end if;
  if l.revoked or l.used_by is not null or l.expires_at <= now() then
    raise exception 'посилання вже не діє' using errcode = '22023';
  end if;
  foreach a in array coalesce(l.apiary_ids, array[null::text]) loop
    -- пасіку, яку тим часом видалили чи віддали, - пропускаємо
    if a is not null and not exists (
        select 1 from public.apiaries p
        where p.id = a and p.owner_id = l.owner_id and p.deleted = 0) then
      continue;
    end if;
    perform public.add_member(l.owner_id, a, l.stock_access, l.fin_access, l.map_access, l.delete_access);
  end loop;
  update public.invite_links set used_by = me, used_at = now() where token = p_token;
  return json_build_object('owner_email', owner_email, 'apiary_names', l.apiary_names);
end
$$;

-- ── хто може викликати ──────────────────────────────────────────────────
-- add_member записує помічником того, хто увійшов, з будь-якими правами: лише зсередини двох функцій вище
revoke execute on function public.add_member(uuid, text, integer, integer, integer, integer),
  public.trg_helper_rights() from public, anon, authenticated;
revoke execute on function public.can_fin(uuid), public.helper_right(uuid, text, text),
  public.set_member_rights(text, boolean, boolean, boolean, boolean),
  public.create_invite_link_rights(text[], boolean, boolean, boolean, boolean) from public, anon;
grant execute on function public.can_fin(uuid), public.helper_right(uuid, text, text),
  public.set_member_rights(text, boolean, boolean, boolean, boolean),
  public.create_invite_link_rights(text[], boolean, boolean, boolean, boolean) to authenticated;
