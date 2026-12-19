-- ============================================================
-- Section 48 — Admission adhikaar + Parent link din (19 Dec 2026)
-- 1) profile_rights me naya tick 'admission': tick wala teacher/
--    staff naya student admission kar sakega (sirf insert).
--    Fees/hisab/vetan isse nahi khulega.
-- 2) students insert: Admin/Principal ya admission tick wala.
--    Select me admission tick wala bhi (naya record turant dikhe,
--    admission letter ban sake).
-- 3) Photo upload: admission tick wala bhi student photo chadha
--    sakega (insert/update), delete sirf Admin/Principal.
-- 4) app_settings 'parent_link_days': sab active login padh
--    sakenge (link banate samay din chahiye), badalna sirf Admin
--    (insert/update/delete pehle se super admin policy hai).
-- ============================================================

-- 1) profile_rights check me 'admission' jodo
alter table public.profile_rights
  drop constraint if exists profile_rights_right_name_check;
alter table public.profile_rights
  add constraint profile_rights_right_name_check
  check (right_name in ('library_manage','library_attendance','admission'));

-- 2) Students: insert admission tick wale ko bhi, select bhi
drop policy if exists students_admin_insert on public.students;
create policy students_admin_insert on public.students
  for insert to authenticated
  with check (public.is_admin() or public.has_right('admission'));

drop policy if exists students_select on public.students;
create policy students_select on public.students
  for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or public.has_right('library_manage')
    or public.has_right('admission')
    or batch_id in (select public.my_batch_ids())
    or id in (select public.my_student_ids())));

-- 3) Photos: admission tick wala photo chadha/badle sakega
drop policy if exists photos_insert on storage.objects;
create policy photos_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos'
    and (public.is_admin() or public.has_right('admission')));
drop policy if exists photos_update on storage.objects;
create policy photos_update on storage.objects
  for update to authenticated
  using (bucket_id = 'photos'
    and (public.is_admin() or public.has_right('admission')))
  with check (bucket_id = 'photos'
    and (public.is_admin() or public.has_right('admission')));

-- 4) parent_link_days sab active login padhen, badle sirf Admin
drop policy if exists app_settings_select on public.app_settings;
create policy app_settings_select on public.app_settings
  for select to authenticated
  using (public.is_admin()
         or (key in ('academy_logo', 'academy_upi_id', 'academy_upi_name',
                     'academy_upi_mobile', 'admission_terms', 'joining_terms',
                     'parent_link_days')
             and public.is_active_user()));
