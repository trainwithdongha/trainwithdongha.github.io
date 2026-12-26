-- 활성·비활성 회원 구분: 이미 운영 중인 프로젝트에서 한 번 실행하세요. 기존 회원은 모두 활성으로 시작합니다.
begin;
alter table public.profiles add column active boolean not null default true;
grant update (active) on public.profiles to authenticated; -- 실제 수정은 기존 규칙대로 트레이너만 가능
commit;
notify pgrst, 'reload schema';
select '활성 회원 구분 준비 완료' as 결과;
