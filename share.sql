-- 트레이너 운동 공개: schema.sql을 실행한 프로젝트에서 한 번 실행하세요. 기존 회원과 기록은 바뀌지 않습니다.
begin;

-- 트레이너가 자기 운동을 보여주기로 한 회원 목록
create table public.shares (
  member_id uuid primary key references public.profiles(id) on delete cascade
);
alter table public.shares enable row level security;
revoke all on public.shares from anon, authenticated;
grant select, insert, delete on public.shares to authenticated;
create policy "본인 또는 트레이너 조회" on public.shares for select to authenticated
  using (member_id = (select auth.uid()) or (select private.is_trainer()));
create policy "트레이너만 공개" on public.shares for insert to authenticated
  with check ((select private.is_trainer()));
create policy "트레이너만 공개 해제" on public.shares for delete to authenticated
  using ((select private.is_trainer()));

-- 공개된 회원에게만 트레이너 운동을 돌려줌. 컨디션(effort)과 메모(memo)는 내보내지 않음
create function public.trainer_workouts()
  returns table (id uuid, date date, title text, note text, exercises jsonb, entries jsonb, submitted boolean)
  language sql stable security definer set search_path = '' as $$
  select w.id, w.date, w.title, w.note, w.exercises, coalesce(l.entries, '{}'::jsonb) - '_e', coalesce(l.submitted, false)
  from public.workouts w
  join public.profiles p on p.id = w.member_id and p.role = 'trainer'
  left join public.logs l on l.workout_id = w.id
  where exists (select 1 from public.shares s where s.member_id = auth.uid())
  order by w.date desc limit 1000
$$;
revoke all on function public.trainer_workouts() from public, anon;
grant execute on function public.trainer_workouts() to authenticated;

commit;
notify pgrst, 'reload schema';
select '공개 기능 준비 완료' as 결과;
