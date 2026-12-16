-- Tathagata PSC Academy — Admin sabse upar (Phase 1.9) migration
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema (Phase 1 + Library + Staff + Teacher Attendance + Principal) chale hone chahiye.
-- Ye Phase 1.8 ko ulta karta hai: ab Principal Admin se upar NAHI hai.
--
-- Rights (naya kram): Admin (sabse upar) > Principal > Teacher/Staff
--   Admin     = sab kuch + user/role management: kisi ko bhi
--               principal/admin/teacher/staff role de sakta hai, Active/Inactive,
--               salary, settings, permanent delete, kisi ke bhi kaam ka Undo.
--   Principal = roz ka bada kaam: student/teacher/staff/batch, fees, library,
--               attendance — par salary nahi, user role nahi badal sakta,
--               permanent delete nahi, settings nahi.
--   Teacher/Staff = pehle jaisa limited.
--   Attendance (student + teacher + staff) = koi bhi login wala le sakta hai.
--
-- Migration ke baad apne aap ko Admin banana mat bhoolna, warna
-- salary/settings/user management dikhna band ho jayega:
--   update public.profiles set role = 'admin' where name = 'Tathagata';

-- ---------- Roles ----------
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','principal','teacher','staff'));

-- ---------- Helper functions ----------
-- Sabse upar wala Admin (super)
create or replace function public.is_super_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'admin' and active);
$$;

-- Sirf Admin wale kaam ke liye (salary, settings, user/role, permanent delete)
create or replace function public.is_admin_only() returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_super_admin();
$$;

create or replace function public.is_principal() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'principal' and active);
$$;

-- is_admin = Admin + Principal (roz ke bade kaam dono kar sakte hain)
create or replace function public.is_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role in ('admin','principal') and active);
$$;

-- ---------- Profiles / user management: sirf Admin rights deta hai ----------
-- Principal profile list dekh sakta hai (teacher/staff login jodne ke liye)
-- aur teacher/staff ka login Active/Inactive kar sakta hai (teacher/staff
-- Inactive karne par login band hota hai), par role/naam nahi badal sakta,
-- aur Admin/Principal ke profile ko haath nahi laga sakta (neeche trigger).
drop policy if exists profiles_select on public.profiles;
drop policy if exists profiles_admin_all on public.profiles;
drop policy if exists profiles_principal_insert on public.profiles;
drop policy if exists profiles_admin_update on public.profiles;
drop policy if exists profiles_principal_delete on public.profiles;
drop policy if exists profiles_super_insert on public.profiles;
drop policy if exists profiles_super_delete on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());
create policy profiles_super_insert on public.profiles for insert to authenticated
  with check (public.is_super_admin());
create policy profiles_admin_update on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy profiles_super_delete on public.profiles for delete to authenticated
  using (public.is_super_admin());

create or replace function public.guard_profile_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_super_admin() then
    if new.role is distinct from old.role
       or new.name is distinct from old.name
       or new.id is distinct from old.id then
      raise exception 'Role/naam sirf Admin badal sakta hai';
    end if;
    if old.role in ('admin','principal')
       and new.active is distinct from old.active then
      raise exception 'Admin/Principal ka login sirf Admin band/chalu kar sakta hai';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists trg_guard_profile on public.profiles;
create trigger trg_guard_profile before update on public.profiles
for each row execute function public.guard_profile_change();

-- ---------- Salary: sirf Admin (Principal ko bhi nahi) ----------
drop policy if exists staff_private_admin_all on public.staff_private;
drop policy if exists staff_private_principal_all on public.staff_private;
drop policy if exists staff_private_super_all on public.staff_private;
create policy staff_private_super_all on public.staff_private for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

drop policy if exists staff_payments_admin_all on public.staff_payments;
drop policy if exists staff_payments_principal_all on public.staff_payments;
drop policy if exists staff_payments_super_all on public.staff_payments;
create policy staff_payments_super_all on public.staff_payments for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

-- ---------- Settings: sirf Admin ----------
drop policy if exists library_settings_admin_all on public.library_settings;
drop policy if exists library_settings_principal_all on public.library_settings;
drop policy if exists library_settings_super_all on public.library_settings;
create policy library_settings_super_all on public.library_settings for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

drop policy if exists fee_structures_admin_all on public.fee_structures;
drop policy if exists fee_structures_principal_all on public.fee_structures;
drop policy if exists fee_structures_super_all on public.fee_structures;
create policy fee_structures_super_all on public.fee_structures for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

-- ---------- History / Undo: Admin kisi ka bhi, baaki sirf apna ----------
drop policy if exists activity_select on public.activity_log;
drop policy if exists activity_update on public.activity_log;
create policy activity_select on public.activity_log for select to authenticated
  using (public.is_super_admin() or actor = auth.uid());
create policy activity_update on public.activity_log for update to authenticated
  using (public.is_super_admin() or actor = auth.uid())
  with check (public.is_super_admin() or actor = auth.uid());

-- ---------- Student list: har login wala dekhe (attendance koi bhi lega) ----------
drop policy if exists students_teacher_select on public.students;
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (public.is_active_user());

-- ---------- Permanent delete: sirf Admin ----------
-- Principal jod/badlav (Active/Inactive, Trash me bhejna) kar sakta hai,
-- par record hamesha ke liye mitana (DELETE) sirf Admin.

drop policy if exists batches_admin_all on public.batches;
drop policy if exists batches_admin_insert on public.batches;
drop policy if exists batches_admin_update on public.batches;
drop policy if exists batches_principal_delete on public.batches;
drop policy if exists batches_super_delete on public.batches;
create policy batches_admin_insert on public.batches for insert to authenticated
  with check (public.is_admin());
create policy batches_admin_update on public.batches for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy batches_super_delete on public.batches for delete to authenticated
  using (public.is_super_admin());

drop policy if exists teachers_admin_all on public.teachers;
drop policy if exists teachers_admin_insert on public.teachers;
drop policy if exists teachers_admin_update on public.teachers;
drop policy if exists teachers_principal_delete on public.teachers;
drop policy if exists teachers_super_delete on public.teachers;
create policy teachers_admin_insert on public.teachers for insert to authenticated
  with check (public.is_admin());
create policy teachers_admin_update on public.teachers for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy teachers_super_delete on public.teachers for delete to authenticated
  using (public.is_super_admin());

drop policy if exists students_admin_all on public.students;
drop policy if exists students_admin_insert on public.students;
drop policy if exists students_admin_update on public.students;
drop policy if exists students_principal_delete on public.students;
drop policy if exists students_super_delete on public.students;
create policy students_admin_insert on public.students for insert to authenticated
  with check (public.is_admin());
create policy students_admin_update on public.students for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy students_super_delete on public.students for delete to authenticated
  using (public.is_super_admin());

drop policy if exists library_members_admin_all on public.library_members;
drop policy if exists library_members_admin_insert on public.library_members;
drop policy if exists library_members_admin_update on public.library_members;
drop policy if exists library_members_principal_delete on public.library_members;
drop policy if exists library_members_super_delete on public.library_members;
create policy library_members_admin_insert on public.library_members for insert to authenticated
  with check (public.is_admin());
create policy library_members_admin_update on public.library_members for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy library_members_super_delete on public.library_members for delete to authenticated
  using (public.is_super_admin());

drop policy if exists books_admin_all on public.books;
drop policy if exists books_admin_insert on public.books;
drop policy if exists books_admin_update on public.books;
drop policy if exists books_principal_delete on public.books;
drop policy if exists books_super_delete on public.books;
create policy books_admin_insert on public.books for insert to authenticated
  with check (public.is_admin());
create policy books_admin_update on public.books for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy books_super_delete on public.books for delete to authenticated
  using (public.is_super_admin());

drop policy if exists book_issues_admin_all on public.book_issues;
drop policy if exists book_issues_admin_insert on public.book_issues;
drop policy if exists book_issues_admin_update on public.book_issues;
drop policy if exists book_issues_principal_delete on public.book_issues;
drop policy if exists book_issues_super_delete on public.book_issues;
create policy book_issues_admin_insert on public.book_issues for insert to authenticated
  with check (public.is_admin());
create policy book_issues_admin_update on public.book_issues for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy book_issues_super_delete on public.book_issues for delete to authenticated
  using (public.is_super_admin());

drop policy if exists staff_admin_all on public.staff;
drop policy if exists staff_admin_insert on public.staff;
drop policy if exists staff_admin_update on public.staff;
drop policy if exists staff_principal_delete on public.staff;
drop policy if exists staff_super_delete on public.staff;
create policy staff_admin_insert on public.staff for insert to authenticated
  with check (public.is_admin());
create policy staff_admin_update on public.staff for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy staff_super_delete on public.staff for delete to authenticated
  using (public.is_super_admin());

drop policy if exists fees_admin_all on public.fees_payments;
drop policy if exists fees_admin_select on public.fees_payments;
drop policy if exists fees_admin_insert on public.fees_payments;
drop policy if exists fees_admin_update on public.fees_payments;
drop policy if exists fees_principal_delete on public.fees_payments;
drop policy if exists fees_super_delete on public.fees_payments;
create policy fees_admin_select on public.fees_payments for select to authenticated
  using (public.is_admin());
create policy fees_admin_insert on public.fees_payments for insert to authenticated
  with check (public.is_admin());
create policy fees_admin_update on public.fees_payments for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy fees_super_delete on public.fees_payments for delete to authenticated
  using (public.is_super_admin());

drop policy if exists library_payments_admin_all on public.library_payments;
drop policy if exists library_payments_admin_select on public.library_payments;
drop policy if exists library_payments_admin_insert on public.library_payments;
drop policy if exists library_payments_admin_update on public.library_payments;
drop policy if exists library_payments_principal_delete on public.library_payments;
drop policy if exists library_payments_super_delete on public.library_payments;
create policy library_payments_admin_select on public.library_payments for select to authenticated
  using (public.is_admin());
create policy library_payments_admin_insert on public.library_payments for insert to authenticated
  with check (public.is_admin());
create policy library_payments_admin_update on public.library_payments for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy library_payments_super_delete on public.library_payments for delete to authenticated
  using (public.is_super_admin());

-- ---------- Attendance koi bhi le sakta hai ----------
-- Student attendance: har Active login (Admin/Principal/Teacher/Staff)
drop policy if exists attendance_admin_all on public.attendance;
drop policy if exists attendance_teacher_select on public.attendance;
drop policy if exists attendance_teacher_insert on public.attendance;
drop policy if exists attendance_teacher_update on public.attendance;
drop policy if exists attendance_select on public.attendance;
drop policy if exists attendance_insert on public.attendance;
drop policy if exists attendance_update on public.attendance;
drop policy if exists attendance_principal_delete on public.attendance;
drop policy if exists attendance_super_delete on public.attendance;
create policy attendance_select on public.attendance for select to authenticated
  using (public.is_active_user());
create policy attendance_insert on public.attendance for insert to authenticated
  with check (public.is_active_user());
create policy attendance_update on public.attendance for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());
create policy attendance_super_delete on public.attendance for delete to authenticated
  using (public.is_super_admin());

-- Teacher attendance: har Active login
drop policy if exists teacher_attendance_admin_all on public.teacher_attendance;
drop policy if exists teacher_attendance_select on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_update on public.teacher_attendance;
drop policy if exists teacher_attendance_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_update on public.teacher_attendance;
drop policy if exists teacher_attendance_principal_delete on public.teacher_attendance;
drop policy if exists teacher_attendance_super_delete on public.teacher_attendance;
create policy teacher_attendance_select on public.teacher_attendance for select to authenticated
  using (public.is_active_user());
create policy teacher_attendance_insert on public.teacher_attendance for insert to authenticated
  with check (public.is_active_user());
create policy teacher_attendance_update on public.teacher_attendance for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());
create policy teacher_attendance_super_delete on public.teacher_attendance for delete to authenticated
  using (public.is_super_admin());

-- Non-teaching staff attendance: har Active login
drop policy if exists staff_attendance_admin_all on public.staff_attendance;
drop policy if exists staff_attendance_select on public.staff_attendance;
drop policy if exists staff_attendance_staff_insert on public.staff_attendance;
drop policy if exists staff_attendance_staff_update on public.staff_attendance;
drop policy if exists staff_attendance_insert on public.staff_attendance;
drop policy if exists staff_attendance_update on public.staff_attendance;
drop policy if exists staff_attendance_principal_delete on public.staff_attendance;
drop policy if exists staff_attendance_super_delete on public.staff_attendance;
create policy staff_attendance_select on public.staff_attendance for select to authenticated
  using (public.is_active_user());
create policy staff_attendance_insert on public.staff_attendance for insert to authenticated
  with check (public.is_active_user());
create policy staff_attendance_update on public.staff_attendance for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());
create policy staff_attendance_super_delete on public.staff_attendance for delete to authenticated
  using (public.is_super_admin());

-- Purana Principal-only helper ab kisi policy me nahi hai, hata do
drop function if exists public.is_principal_only();

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
