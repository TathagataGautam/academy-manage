-- Tathagata PSC Academy — Principal / Admin roles (Phase 1.8) migration
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema (Phase 1 + Library + Staff + Teacher Attendance) chale hone chahiye.
--
-- Rights:
--   Principal = sab kuch: login/user management, salary, settings,
--               Trash se permanent delete, kisi ke bhi kaam ka Undo.
--   Admin     = roz ka kaam: student/teacher/staff/batch jodna-badalna,
--               Active/Inactive, fees, library — par salary nahi,
--               user management nahi, permanent delete nahi, settings nahi.
--   Teacher/Staff = pehle jaisa limited.
--   Attendance (student + teacher + staff) = koi bhi login wala le sakta hai.
--
-- Migration ke baad apne aap ko Principal banana mat bhoolna, warna
-- salary/settings dikhna band ho jayega (Admin ke paas woh rights nahi):
--   update public.profiles set role = 'principal' where name = 'Tathagata';

-- ---------- Role: principal jodo ----------
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('principal','admin','teacher','staff'));

-- ---------- Helper functions ----------
create or replace function public.is_principal() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'principal' and active);
$$;

-- Sirf Principal wale kaam ke liye (salary, settings, user, permanent delete)
create or replace function public.is_principal_only() returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_principal();
$$;

-- is_admin ab Principal + Admin dono ko maanta hai (Principal >= Admin),
-- taaki roz ke kaam wali purani policies dono par chalein.
create or replace function public.is_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role in ('principal','admin') and active);
$$;

-- ---------- Profiles / user management: sirf Principal ----------
-- Admin profile list dekh sakta hai (teacher/staff login jodne ke liye)
-- aur Active/Inactive kar sakta hai, par role/naam nahi badal sakta (neeche trigger).
drop policy if exists profiles_select on public.profiles;
drop policy if exists profiles_admin_all on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());
create policy profiles_principal_insert on public.profiles for insert to authenticated
  with check (public.is_principal_only());
create policy profiles_admin_update on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy profiles_principal_delete on public.profiles for delete to authenticated
  using (public.is_principal_only());

create or replace function public.guard_profile_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_principal_only()
     and (new.role is distinct from old.role
          or new.name is distinct from old.name
          or new.id is distinct from old.id) then
    raise exception 'Role/naam sirf Principal badal sakta hai';
  end if;
  return new;
end $$;
drop trigger if exists trg_guard_profile on public.profiles;
create trigger trg_guard_profile before update on public.profiles
for each row execute function public.guard_profile_change();

-- ---------- Salary: sirf Principal (Admin ko bhi nahi) ----------
drop policy if exists staff_private_admin_all on public.staff_private;
create policy staff_private_principal_all on public.staff_private for all to authenticated
  using (public.is_principal_only()) with check (public.is_principal_only());

drop policy if exists staff_payments_admin_all on public.staff_payments;
create policy staff_payments_principal_all on public.staff_payments for all to authenticated
  using (public.is_principal_only()) with check (public.is_principal_only());

-- ---------- Settings: sirf Principal ----------
drop policy if exists library_settings_admin_all on public.library_settings;
create policy library_settings_principal_all on public.library_settings for all to authenticated
  using (public.is_principal_only()) with check (public.is_principal_only());

drop policy if exists fee_structures_admin_all on public.fee_structures;
create policy fee_structures_principal_all on public.fee_structures for all to authenticated
  using (public.is_principal_only()) with check (public.is_principal_only());

-- ---------- History / Undo: Principal kisi ka bhi, baaki sirf apna ----------
drop policy if exists activity_select on public.activity_log;
drop policy if exists activity_update on public.activity_log;
create policy activity_select on public.activity_log for select to authenticated
  using (public.is_principal_only() or actor = auth.uid());
create policy activity_update on public.activity_log for update to authenticated
  using (public.is_principal_only() or actor = auth.uid())
  with check (public.is_principal_only() or actor = auth.uid());

-- ---------- Student list: har login wala dekhe (attendance koi bhi lega) ----------
drop policy if exists students_teacher_select on public.students;
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (public.is_active_user());

-- ---------- Permanent delete: sirf Principal ----------
-- Admin jod/badlav (Active/Inactive, Trash me bhejna) kar sakta hai,
-- par record hamesha ke liye mitana (DELETE) sirf Principal.
-- Isliye har table ki admin_all policy todkar insert/update Admin ko,
-- delete Principal ko diya hai. Select policies pehle se hain.
drop policy if exists batches_admin_all on public.batches;
create policy batches_admin_insert on public.batches for insert to authenticated
  with check (public.is_admin());
create policy batches_admin_update on public.batches for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy batches_principal_delete on public.batches for delete to authenticated
  using (public.is_principal_only());

drop policy if exists teachers_admin_all on public.teachers;
create policy teachers_admin_insert on public.teachers for insert to authenticated
  with check (public.is_admin());
create policy teachers_admin_update on public.teachers for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy teachers_principal_delete on public.teachers for delete to authenticated
  using (public.is_principal_only());

drop policy if exists students_admin_all on public.students;
create policy students_admin_insert on public.students for insert to authenticated
  with check (public.is_admin());
create policy students_admin_update on public.students for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy students_principal_delete on public.students for delete to authenticated
  using (public.is_principal_only());

drop policy if exists fees_admin_all on public.fees_payments;
create policy fees_admin_select on public.fees_payments for select to authenticated
  using (public.is_admin());
create policy fees_admin_insert on public.fees_payments for insert to authenticated
  with check (public.is_admin());
create policy fees_admin_update on public.fees_payments for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy fees_principal_delete on public.fees_payments for delete to authenticated
  using (public.is_principal_only());

drop policy if exists library_members_admin_all on public.library_members;
create policy library_members_admin_insert on public.library_members for insert to authenticated
  with check (public.is_admin());
create policy library_members_admin_update on public.library_members for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy library_members_principal_delete on public.library_members for delete to authenticated
  using (public.is_principal_only());

drop policy if exists library_payments_admin_all on public.library_payments;
create policy library_payments_admin_insert on public.library_payments for insert to authenticated
  with check (public.is_admin());
create policy library_payments_admin_update on public.library_payments for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy library_payments_principal_delete on public.library_payments for delete to authenticated
  using (public.is_principal_only());

drop policy if exists books_admin_all on public.books;
create policy books_admin_insert on public.books for insert to authenticated
  with check (public.is_admin());
create policy books_admin_update on public.books for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy books_principal_delete on public.books for delete to authenticated
  using (public.is_principal_only());

drop policy if exists book_issues_admin_all on public.book_issues;
create policy book_issues_admin_insert on public.book_issues for insert to authenticated
  with check (public.is_admin());
create policy book_issues_admin_update on public.book_issues for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy book_issues_principal_delete on public.book_issues for delete to authenticated
  using (public.is_principal_only());

drop policy if exists staff_admin_all on public.staff;
create policy staff_admin_insert on public.staff for insert to authenticated
  with check (public.is_admin());
create policy staff_admin_update on public.staff for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy staff_principal_delete on public.staff for delete to authenticated
  using (public.is_principal_only());

-- ---------- Attendance koi bhi le sakta hai ----------
-- Student attendance: har Active login (Principal/Admin/Teacher/Staff)
drop policy if exists attendance_admin_all on public.attendance;
drop policy if exists attendance_teacher_select on public.attendance;
drop policy if exists attendance_teacher_insert on public.attendance;
drop policy if exists attendance_teacher_update on public.attendance;
create policy attendance_select on public.attendance for select to authenticated
  using (public.is_active_user());
create policy attendance_insert on public.attendance for insert to authenticated
  with check (public.is_active_user());
create policy attendance_update on public.attendance for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());
create policy attendance_principal_delete on public.attendance for delete to authenticated
  using (public.is_principal_only());

-- Teacher attendance: har Active login
drop policy if exists teacher_attendance_admin_all on public.teacher_attendance;
drop policy if exists teacher_attendance_select on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_update on public.teacher_attendance;
create policy teacher_attendance_select on public.teacher_attendance for select to authenticated
  using (public.is_active_user());
create policy teacher_attendance_insert on public.teacher_attendance for insert to authenticated
  with check (public.is_active_user());
create policy teacher_attendance_update on public.teacher_attendance for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());
create policy teacher_attendance_principal_delete on public.teacher_attendance for delete to authenticated
  using (public.is_principal_only());

-- Non-teaching staff attendance: har Active login
drop policy if exists staff_attendance_admin_all on public.staff_attendance;
drop policy if exists staff_attendance_select on public.staff_attendance;
drop policy if exists staff_attendance_staff_insert on public.staff_attendance;
drop policy if exists staff_attendance_staff_update on public.staff_attendance;
create policy staff_attendance_select on public.staff_attendance for select to authenticated
  using (public.is_active_user());
create policy staff_attendance_insert on public.staff_attendance for insert to authenticated
  with check (public.is_active_user());
create policy staff_attendance_update on public.staff_attendance for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());
create policy staff_attendance_principal_delete on public.staff_attendance for delete to authenticated
  using (public.is_principal_only());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
