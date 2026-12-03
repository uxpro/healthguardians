-- Tests of supabase/hg_events.sql. Run by supabase/test/run.sh on the Fluffy Bytes test database
-- (it uses the test.login / test.assert helpers of the Fluffy Bytes test suite).
insert into auth.users (id, email, raw_user_meta_data) values
  ('f0000000-0000-0000-0000-000000000011', 'hg.user@example.org',   '{"first_name":"H","family_name":"G","birthdate":"1950-01-01"}'),
  ('f0000000-0000-0000-0000-000000000012', 'hg.other@example.org',  '{"first_name":"O","family_name":"T","birthdate":"1950-01-01"}'),
  ('f0000000-0000-0000-0000-000000000013', 'hg.banned@example.org', '{"first_name":"B","family_name":"N","birthdate":"1950-01-01"}');
update public.profiles set status = 'banned' where id = 'f0000000-0000-0000-0000-000000000013';

-- an account logs its own events; user_id comes from the JWT
select test.login('f0000000-0000-0000-0000-000000000011');
set role authenticated;
insert into public.hg_events (session_id, event_type, mode, question, answer)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'mood_answer', 'listening', 'How are you today?', 'good');
insert into public.hg_events (session_id, event_type, mode, details)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'exercise_demo', 'action', '{"duration_ms":10000}');
select test.assert((select count(*) from public.hg_events) = 2, 'own events readable');
select test.assert((select user_id from public.hg_events limit 1) = 'f0000000-0000-0000-0000-000000000011', 'user_id defaults to auth.uid()');
select test.expect_error($$insert into public.hg_events (user_id, session_id, event_type)
  values ('f0000000-0000-0000-0000-000000000012', gen_random_uuid(), 'mood_answer')$$, 'row-level security');
select test.expect_error($$insert into public.hg_events (session_id, event_type) values (gen_random_uuid(), 'drop_tables')$$, 'check constraint');
select test.expect_error($$insert into public.hg_events (session_id, event_type, answer) values (gen_random_uuid(), 'mood_answer', repeat('x', 101))$$, 'check constraint');
select test.expect_error($$insert into public.hg_events (session_id, event_type, details) values (gen_random_uuid(), 'mood_answer', '[1]')$$, 'check constraint');
select test.expect_error($$update public.hg_events set answer = 'bad'$$, 'permission denied');
select test.expect_error($$delete from public.hg_events$$, 'permission denied');
reset role;

-- another account does not see them
select test.login('f0000000-0000-0000-0000-000000000012');
set role authenticated;
select test.assert((select count(*) from public.hg_events) = 0, 'other accounts see no events');
reset role;

-- banned accounts can neither write nor read
select test.login('f0000000-0000-0000-0000-000000000013');
set role authenticated;
select test.expect_error($$insert into public.hg_events (session_id, event_type) values (gen_random_uuid(), 'session_started')$$, 'row-level security');
reset role;

-- anonymous callers have no access
select test.login(null);
set role anon;
select test.expect_error($$select * from public.hg_events$$, 'permission denied');
select test.expect_error($$insert into public.hg_events (session_id, event_type) values (gen_random_uuid(), 'session_started')$$, 'permission denied');
reset role;

-- admins read every account's events
select test.login((select id from public.profiles where role = 'admin' and status = 'active' limit 1));
set role authenticated;
select test.assert((select count(*) from public.hg_events) = 2, 'admin reads all events');
reset role;

-- deleting the account removes its events
delete from auth.users where id = 'f0000000-0000-0000-0000-000000000011';
select test.assert(not exists (select 1 from public.hg_events), 'events removed with the account');
