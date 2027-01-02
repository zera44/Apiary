-- Права помічника: склад, фінанси, карта й видалення - окремо; стара версія застосунку працює, як і раніше.
begin;
select tests.login('00000000-0000-0000-0000-00000000000a', 'olena@gmail.com');
set role authenticated;
insert into public.apiaries (id, name, updated_at) values ('r-1', 'Перша', 1);
insert into public.elements (id, apiary_id, x, y, type, label, updated_at) values
  ('r-h1', 'r-1', 0, 0, 'hive', 'Вулик 1', 1), ('r-h2', 'r-1', 1, 0, 'hive', 'Вулик 2', 1);
insert into public.stock_items (id, name, unit, created_at) values ('r-s', 'Цукор', 'кг', 1);
insert into public.fin_categories (id, name, kind) values ('r-c', 'Корми', 'expense');

-- працівник: лише огляди й склад
insert into public.invitations (id, to_email, stock_access, fin_access, map_access, delete_access)
  values ('r-inv', 'petro@gmail.com', 1, 0, 0, 0);
select tests.login('00000000-0000-0000-0000-00000000000b', 'petro@gmail.com');
select public.respond_invitation('r-inv', true);
select tests.ok(tests.n('public.stock_items') = 1, 'склад видно');
select tests.ok(tests.n('public.fin_categories') = 0, 'фінансів не видно');
select tests.ok(tests.n('public.elements') = 2, 'вулики видно');
-- огляд записати може
insert into public.hive_notes (id, element_id, text, note_date, created_at, updated_at) values ('r-n', 'r-h1', 'матка є', 1, 1, 1);
select tests.ok(tests.n('public.hive_notes') = 1, 'огляд записано');
-- карту - ні: ні пересунути, ні поставити, ні прибрати
select tests.fails($q$update public.elements set x = 5, updated_at = 2 where id = 'r-h1'$q$);
select tests.fails($q$insert into public.elements (id, apiary_id, x, y, type, updated_at) values ('r-h3', 'r-1', 3, 0, 'hive', 2)$q$);
select tests.fails($q$update public.elements set deleted = 1, updated_at = 2 where id = 'r-h1'$q$);
select tests.fails($q$select public.set_member_rights((select id from public.apiary_members), true, true, true, true)$q$);
select tests.fails($q$select public.add_member('00000000-0000-0000-0000-00000000000a', null, 1, 1, 1, 1)$q$);

-- власниця дозволила видаляти, але не пересувати
select tests.login('00000000-0000-0000-0000-00000000000a', 'olena@gmail.com');
select public.set_member_rights(id, false, true, false, true) from public.apiary_members;
select tests.login('00000000-0000-0000-0000-00000000000b', 'petro@gmail.com');
select tests.ok(tests.n('public.stock_items') = 0 and tests.n('public.fin_categories') = 1, 'склад закрито, фінанси відкрито');
-- телефон надсилає «додати або оновити»
insert into public.elements (id, apiary_id, x, y, type, label, deleted, updated_at) values ('r-h1', 'r-1', 0, 0, 'hive', 'Вулик 1', 1, 3)
  on conflict (id) do update set deleted = excluded.deleted, x = excluded.x, updated_at = excluded.updated_at;
select tests.ok((select deleted from public.elements where id = 'r-h1') = 1, 'видалив');
select tests.fails($q$update public.elements set x = 7, updated_at = 4 where id = 'r-h2'$q$);

-- карту дозволено
select tests.login('00000000-0000-0000-0000-00000000000a', 'olena@gmail.com');
select public.set_member_rights(id, false, false, true, false) from public.apiary_members;
select tests.login('00000000-0000-0000-0000-00000000000b', 'petro@gmail.com');
update public.elements set x = 7, updated_at = 5 where id = 'r-h2';
select tests.ok((select x from public.elements where id = 'r-h2') = 7, 'пересунув');
insert into public.hive_notes (id, element_id, text, note_date, created_at, updated_at) values ('r-n2', 'r-h2', 'сім вуличок', 1, 1, 1);
select tests.fails($q$update public.elements set deleted = 1, updated_at = 6 where id = 'r-h2'$q$);
-- поставив не там - прибирає: записів про цей вулик ще немає
insert into public.elements (id, apiary_id, x, y, type, updated_at) values ('r-h4', 'r-1', 4, 0, 'hive', 6);
update public.elements set deleted = 1, updated_at = 7 where id = 'r-h4';
select tests.ok((select deleted from public.elements where id = 'r-h4') = 1, 'свій порожній прибрав');

-- старий перемикач: склад і фінанси разом; старе запрошення - карта й видалення дозволені
select tests.login('00000000-0000-0000-0000-00000000000a', 'olena@gmail.com');
select public.set_member_stock_access(id, true) from public.apiary_members;
select tests.ok(tests.n('public.apiary_members', 'stock_access = 1 and fin_access = 1') = 1, 'разом');
insert into public.invitations (id, to_email, stock_access) values ('r-old', 'ivan@gmail.com', 1);
select tests.login('00000000-0000-0000-0000-00000000000c', 'ivan@gmail.com');
select public.respond_invitation('r-old', true);
select tests.ok(tests.n('public.apiary_members', 'stock_access = 1 and fin_access = 1 and map_access = 1 and delete_access = 1') = 1, 'як раніше');

-- посилання з правами
select tests.login('00000000-0000-0000-0000-00000000000a', 'olena@gmail.com');
select public.remove_member(id) from public.apiary_members where deleted = 0;
create temp table link on commit drop as select public.create_invite_link_rights(null, false, true, false, false) as t;
grant select on link to authenticated;
select tests.login('00000000-0000-0000-0000-00000000000b', 'petro@gmail.com');
select public.accept_invite_link((select t from link));
select tests.ok(tests.n('public.apiary_members', 'deleted = 0 and stock_access = 0 and fin_access = 1 and map_access = 0 and delete_access = 0') = 1,
  'права - як у посиланні, старі не повернулись');
rollback;
