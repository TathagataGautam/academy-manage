-- ============================================================
-- Section 42 — Poori jaanch ke sudhaar (17 Dec 2026)
-- 1) SMS queue me 'sending' status: bhejने se pehle daava, taaki
--    do phone/tab ek hi SMS dobara na bhejein.
-- 2) app_settings: logo/UPI/terms har active login ko (portal
--    online fees ke liye UPI mobile bhi), baaki sirf Admin+Principal.
-- 3) profile_id badalna sirf Admin: Principal kisi teacher/staff
--    record ko apne profile se jodkar uska vetan nahi dekh sakega.
--    Signup claim (khali profile_id par khud ko jodna) chalega.
-- 4) parent_links ki pehchan (student/family/member/token) sirf
--    Admin badal sakega; library wala sirf link band kar sakega.
-- 5) Batch/library adhikaar sirf teacher/staff role par chalega —
--    role student ho jaye to purane tick kaam nahi karenge.
-- ============================================================

alter table public.sms_queue
  drop constraint if exists sms_queue_status_check;
alter table public.sms_queue
  add constraint sms_queue_status_check
  check (status in ('pending','sending','sent','failed','cancelled'));

drop policy if exists app_settings_select on public.app_settings;
create policy app_settings_select on public.app_settings
  for select to authenticated
  using (public.is_admin()
         or (key in ('academy_logo', 'academy_upi_id', 'academy_upi_name',
                     'academy_upi_mobile', 'admission_terms', 'joining_terms')
             and public.is_active_user()));

create or replace function public.guard_profile_link()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  if new.profile_id is distinct from old.profile_id
     and not public.is_super_admin()
     and not (old.profile_id is null and new.profile_id = auth.uid()) then
    raise exception 'profile link sirf Admin badal sakta hai';
  end if;
  return new;
end $$;

drop trigger if exists guard_teacher_profile_link on public.teachers;
create trigger guard_teacher_profile_link
  before update on public.teachers
  for each row execute function public.guard_profile_link();
drop trigger if exists guard_staff_profile_link on public.staff;
create trigger guard_staff_profile_link
  before update on public.staff
  for each row execute function public.guard_profile_link();
drop trigger if exists guard_student_profile_link on public.students;
create trigger guard_student_profile_link
  before update on public.students
  for each row execute function public.guard_profile_link();

create or replace function public.guard_parent_link_identity()
returns trigger language plpgsql security definer
set search_path = public as $$
begin
  if not public.is_super_admin()
     and (new.student_id is distinct from old.student_id
       or new.library_member_id is distinct from old.library_member_id
       or new.family_id is distinct from old.family_id
       or new.teacher_id is distinct from old.teacher_id
       or new.staff_id is distinct from old.staff_id
       or new.token_hash is distinct from old.token_hash) then
    raise exception 'link ki pehchan sirf Admin badal sakta hai';
  end if;
  return new;
end $$;

drop trigger if exists guard_parent_link_identity on public.parent_links;
create trigger guard_parent_link_identity
  before update on public.parent_links
  for each row execute function public.guard_parent_link_identity();

create or replace function public.my_batch_ids() returns setof uuid
language sql security definer stable set search_path = public as $$
  select pb.batch_id from public.profile_batches pb
  join public.profiles pr on pr.id = pb.profile_id
  where pb.profile_id = auth.uid() and pr.active
    and pr.role in ('teacher', 'staff');
$$;

create or replace function public.has_right(p_right text) returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.profile_rights pr
    join public.profiles p on p.id = pr.profile_id
    where pr.profile_id = auth.uid()
      and pr.right_name = p_right
      and p.active
      and p.role in ('teacher', 'staff'));
$$;
