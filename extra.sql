-- 쉬는 날에도 회원이 따로 한 운동을 적거나 하고 싶은 운동을 미리 넣을 수 있게 함: 이미 운영 중인 프로젝트에서 한 번 실행하세요. 기존 회원과 기록은 바뀌지 않습니다.
begin;

-- 그날 빈 기록장을 하나 만듦(이미 있으면 그것을 씀). 회원은 자기 것만, 프로그램 내용은 여전히 못 만듦
create function public.open_free_day(day date) returns uuid
  language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); w uuid;
begin
  if me is null or not exists (select 1 from public.profiles where id = me) then raise exception '권한이 없습니다' using errcode = '42501'; end if;
  if day is null or day > current_date + 366 or day < current_date - 366 then raise exception '날짜를 확인해 주세요' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text || day::text, 0)); -- 두 번 눌러도 하나만
  select id into w from public.workouts where member_id = me and date = day and exercises = '[]'::jsonb limit 1;
  if w is null then insert into public.workouts (member_id, date, title) values (me, day, '따로 한 운동') returning id into w; end if;
  return w;
end $$;

-- 적은 것을 다 지웠을 때 빈 기록장을 치움. 프로그램이 있거나 코멘트를 받은 날은 지우지 않음
create function public.close_free_day(w uuid) returns boolean
  language plpgsql security definer set search_path = '' as $$
begin
  delete from public.workouts where id = w and member_id = auth.uid() and exercises = '[]'::jsonb
    and not exists (select 1 from public.feedback f where f.workout_id = w);
  return found;
end $$;

revoke all on function public.open_free_day(date), public.close_free_day(uuid) from public, anon;
grant execute on function public.open_free_day(date), public.close_free_day(uuid) to authenticated;

commit;
notify pgrst, 'reload schema';
select '쉬는 날 기록 준비 완료' as 결과;
