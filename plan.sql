-- 프로그램이 없는 앞날에도 회원이 하고 싶은 운동을 미리 넣을 수 있게 함(1년 뒤까지). 이미 운영 중인 프로젝트에서 한 번 실행하세요. 기존 회원과 기록은 바뀌지 않습니다.
create or replace function public.open_free_day(day date) returns uuid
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

select '미리 넣기 준비 완료' as 결과;
