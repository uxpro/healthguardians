-- HealthGuardians event log: table public.hg_events in the Fluffy Bytes PRODUCTION Supabase project.
-- HealthGuardians is a separate project; it only shares that Supabase project (and its accounts) to
-- stay within the free plan. This script is the only place the table is defined: the Fluffy Bytes
-- migrations never create or change it.
--
-- Run once in the SQL editor of the production project (czrynqwimujjpijosqfg). Safe to run again.
--
-- Uses from the Fluffy Bytes schema: auth.users (the shared accounts), public.current_app_role()
-- (null for banned accounts) and public.is_admin(). If those move or the projects separate, only the
-- two policies below need new role checks.
--
-- The app writes one row per step of a check-in. Accounts write and read only their own events;
-- admins read all. Rows cannot be changed or deleted by the app; they are removed with the account.
begin;

do $$
begin
  if to_regprocedure('public.current_app_role()') is null or to_regprocedure('public.is_admin()') is null then
    raise exception 'public.current_app_role() and public.is_admin() are missing: run this in the Fluffy Bytes production project';
  end if;
end $$;

create table if not exists public.hg_events (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  session_id  uuid not null,
  event_type  text not null check (event_type in
                ('session_started', 'mood_answer', 'medication_answer', 'exercise_demo', 'session_completed')),
  mode        text check (mode in ('idle', 'speaking', 'listening', 'action')),
  question    text check (char_length(question) <= 200),
  answer      text check (char_length(answer) <= 100),
  details     jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object' and pg_column_size(details) <= 4096),
  client_time timestamptz,
  created_at  timestamptz not null default now()
);

create index if not exists hg_events_user_time on public.hg_events (user_id, created_at desc);
create index if not exists hg_events_session on public.hg_events (session_id);

alter table public.hg_events enable row level security;
revoke all on public.hg_events from anon, authenticated;
grant select, insert on public.hg_events to authenticated;

drop policy if exists hg_events_insert_own on public.hg_events;
create policy hg_events_insert_own on public.hg_events for insert to authenticated
  with check (user_id = auth.uid() and public.current_app_role() is not null);   -- banned accounts: no role

drop policy if exists hg_events_read_own on public.hg_events;
create policy hg_events_read_own on public.hg_events for select to authenticated
  using ((user_id = auth.uid() and public.current_app_role() is not null) or public.is_admin());

commit;
