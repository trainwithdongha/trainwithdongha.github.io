-- 최고 기록과 비밀번호 새로 정하기: 이미 운영 중인 프로젝트에서 한 번 실행하세요. 기존 회원과 기록은 바뀌지 않습니다.
begin;

-- 회원별 최고 기록. 날짜별로 남겨 변화도 볼 수 있게 함
create table public.maxes (
  member_id uuid not null references public.profiles(id) on delete cascade,
  lift text not null check (char_length(lift) between 1 and 60),
  date date not null,
  weight numeric not null check (weight > 0 and weight < 2000),
  unit text not null default 'kg' check (unit in ('kg','lb')),
  primary key (member_id, lift, date)
);
alter table public.maxes enable row level security;
revoke all on public.maxes from anon, authenticated;
grant select, insert, update, delete on public.maxes to authenticated;
create policy "본인 또는 트레이너" on public.maxes for all to authenticated
  using (member_id = (select auth.uid()) or (select private.is_trainer()))
  with check (member_id = (select auth.uid()) or (select private.is_trainer()));

-- 회원이 비밀번호를 잊었을 때 트레이너가 숫자 6자리로 새로 정함. 트레이너 계정의 비밀번호는 바꿀 수 없음
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create function public.set_member_password(member uuid, new_password text) returns void
  language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_trainer() then raise exception '권한이 없습니다' using errcode = '42501'; end if;
  if new_password is null or new_password !~ '^[0-9]{6}$' then raise exception '숫자 6자리여야 합니다' using errcode = '22023'; end if;
  update auth.users set encrypted_password = extensions.crypt(new_password, extensions.gen_salt('bf', 10)), updated_at = now()
    where id = member and exists (select 1 from public.profiles p where p.id = member and p.role = 'member');
  if not found then raise exception '회원을 찾지 못했습니다' using errcode = 'P0002'; end if;
end $$;
revoke all on function public.set_member_password(uuid, text) from public, anon;
grant execute on function public.set_member_password(uuid, text) to authenticated;

commit;
notify pgrst, 'reload schema';
select '최고 기록과 비밀번호 기능 준비 완료' as 결과;
