-- Журнал запитів до помічника: пише лише службова роль (функція assistant),
-- у таблиці лише час і текст (без людини), телефон і anon її не бачать.
begin;

set role service_role;
insert into public.assistant_requests (text) values ('відкрий склад');
select tests.ok((select count(*) from public.assistant_requests) = 1, 'службова роль пише запит');
select tests.ok((select at from public.assistant_requests) > now() - interval '1 minute', 'час ставить база');
select tests.fails($q$insert into public.assistant_requests (text) values ('')$q$, '23514');
select tests.fails($q$insert into public.assistant_requests (text) values (repeat('а', 2001))$q$, '23514');
reset role;

-- у таблиці лише дві колонки: часу й тексту (жодного id людини, пошти, пристрою)
select tests.ok((select array_agg(column_name::text order by column_name)
                 from information_schema.columns
                 where table_schema = 'public' and table_name = 'assistant_requests') = array['at', 'text'],
                'у журналі лише at і text');

select tests.login('00000000-0000-0000-0000-00000000000a', 'olena@gmail.com');
set role authenticated;
select tests.fails($q$select count(*) from public.assistant_requests$q$);
select tests.fails($q$insert into public.assistant_requests (text) values ('x')$q$);
select tests.fails($q$delete from public.assistant_requests$q$);
reset role;

select set_config('request.jwt.claims', '', false);
set role anon;
select tests.fails($q$select count(*) from public.assistant_requests$q$);
reset role;

rollback;
