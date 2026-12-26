-- 운동 노트: Supabase SQL Editor에 전체를 붙여 넣고 한 번 실행하세요.
begin;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  role text not null default 'member' check (role in ('trainer','member'))
);
create table public.workouts (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.profiles(id) on delete cascade,
  date date not null,
  title text not null check (char_length(title) between 1 and 80),
  note text not null default '',
  exercises jsonb not null default '[]' check (jsonb_typeof(exercises) = 'array')
);
create index workouts_member_date on public.workouts (member_id, date desc);
create table public.logs (
  workout_id uuid primary key references public.workouts(id) on delete cascade,
  entries jsonb not null default '{}' check (jsonb_typeof(entries) = 'object'),
  effort text not null default '',
  memo text not null default '' check (char_length(memo) <= 2000),
  submitted boolean not null default false,
  saved_at timestamptz not null default now()
);
create table public.feedback (
  workout_id uuid primary key references public.workouts(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  saved_at timestamptz not null default now()
);

-- 권한 판정 함수 (외부 API로 노출되지 않는 스키마)
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;
create function private.is_trainer() returns boolean
  language sql stable security definer set search_path = '' as
  $$ select exists (select 1 from public.profiles where id = auth.uid() and role = 'trainer') $$;
create function private.owns_workout(w uuid) returns boolean
  language sql stable security definer set search_path = '' as
  $$ select exists (select 1 from public.workouts where id = w and member_id = auth.uid()) $$;

-- 계정이 만들어지면 항상 '회원'으로 등록 (트레이너 지정은 SQL로만 가능)
create function private.new_user() returns trigger
  language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, name)
  values (new.id, coalesce(nullif(left(split_part(new.email, '@', 1), 40), ''), '회원'));
  return new;
end $$;
revoke all on all functions in schema private from public;
grant execute on function private.is_trainer(), private.owns_workout(uuid) to authenticated;
create trigger training_new_user after insert on auth.users
  for each row execute function private.new_user();
insert into public.profiles (id, name)
  select id, coalesce(nullif(left(split_part(email, '@', 1), 40), ''), '회원') from auth.users
  on conflict do nothing;

alter table public.profiles enable row level security;
alter table public.workouts enable row level security;
alter table public.logs     enable row level security;
alter table public.feedback enable row level security;

revoke all on public.profiles, public.workouts, public.logs, public.feedback from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (name) on public.profiles to authenticated;
grant select, insert, update, delete on public.workouts, public.feedback to authenticated;
grant select, insert, update on public.logs to authenticated;

create policy "본인 또는 트레이너 조회" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_trainer()));
create policy "트레이너만 이름 수정" on public.profiles for update to authenticated
  using ((select private.is_trainer())) with check ((select private.is_trainer()));

create policy "본인 프로그램 조회" on public.workouts for select to authenticated
  using (member_id = (select auth.uid()) or (select private.is_trainer()));
create policy "트레이너 프로그램 등록" on public.workouts for insert to authenticated
  with check ((select private.is_trainer()));
create policy "트레이너 프로그램 수정" on public.workouts for update to authenticated
  using ((select private.is_trainer())) with check ((select private.is_trainer()));
create policy "트레이너 프로그램 삭제" on public.workouts for delete to authenticated
  using ((select private.is_trainer()));

create policy "본인 기록 조회" on public.logs for select to authenticated
  using (private.owns_workout(workout_id) or (select private.is_trainer()));
create policy "본인 기록 등록" on public.logs for insert to authenticated
  with check (private.owns_workout(workout_id));
create policy "본인 기록 수정" on public.logs for update to authenticated
  using (private.owns_workout(workout_id)) with check (private.owns_workout(workout_id));

create policy "본인 피드백 조회" on public.feedback for select to authenticated
  using (private.owns_workout(workout_id) or (select private.is_trainer()));
create policy "트레이너 피드백 등록" on public.feedback for insert to authenticated
  with check ((select private.is_trainer()));
create policy "트레이너 피드백 수정" on public.feedback for update to authenticated
  using ((select private.is_trainer())) with check ((select private.is_trainer()));
create policy "트레이너 피드백 삭제" on public.feedback for delete to authenticated
  using ((select private.is_trainer()));

commit;

-- 트레이너 지정: 본인 계정을 만든 뒤 이메일을 바꿔 따로 실행하세요.
-- update public.profiles set role = 'trainer', name = '트레이너'
--   where id = (select id from auth.users where email = '내이메일@example.com');
