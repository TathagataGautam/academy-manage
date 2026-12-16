-- Tathagata PSC Academy — Student/Parent Portal + Sibling/Family +
-- Online UPI Fees Payment (Admin confirm) — 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, students, batches,
-- fees_payments, attendance, tests/test_marks, timetable, notices,
-- library_members, app_settings, is_admin = Admin+Principal,
-- is_super_admin = sirf Admin, is_active_user, my_batch_ids).
--
-- Design:
-- * Student form me Admin portal email bharega. Student/parent login
--   screen par usi email se apna password banayega — system email
--   match karke profile role='student' bana dega aur student record
--   se jod dega. Jis email ko Admin ne add nahi kiya, access nahi.
-- * Ek parent email kai bhai-behen par ho sakta hai; family se jude
--   sab student usi portal me dikhenge. Har student ka apna personal
--   profile/fees/receipt alag rahega — ek saath fees paid ho to bhi
--   har ek ke hisse ki alag fees_payments entry banti hai
--   (family_group se judi hui), isliye personal profile me apna
--   hissa saaf dikhta hai.
-- * Online payment gateway nahi hai: parent academy UPI par pay karke
--   UTR bharta hai, Admin bank/UPI me paisa dekhkar confirm karta hai,
--   tabhi fees entry + receipt banti hai. Auto-confirm ka daava nahi.
-- Migration na chala ho to app tootta nahi — naye hisso par notice.

-- ---------- Profiles: student role ----------
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','principal','teacher','staff','student'));

-- ---------- Family / Sibling ----------
create table if not exists public.families (
  id uuid primary key default gen_random_uuid(),
  name text,                            -- jaise "Kashyap परिवार"
  parent_name text,
  mobile text,
  email text,
  note text,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Students: portal email + login link + family ----------
alter table public.students add column if not exists portal_email text;
alter table public.students
  add column if not exists profile_id uuid references public.profiles(id) on delete set null;
alter table public.students
  add column if not exists family_id uuid references public.families(id) on delete set null;
create index if not exists idx_students_portal_email
  on public.students(lower(portal_email)) where portal_email is not null;
create index if not exists idx_students_profile
  on public.students(profile_id) where profile_id is not null;
create index if not exists idx_students_family
  on public.students(family_id) where family_id is not null;

-- ---------- Fees: family group + online payment link ----------
alter table public.fees_payments add column if not exists family_group uuid;
create index if not exists idx_fees_family_group
  on public.fees_payments(family_group) where family_group is not null;

-- ---------- Online payment request (UPI + UTR, Admin confirm) ----------
create table if not exists public.online_payment_requests (
  id uuid primary key default gen_random_uuid(),
  student_id uuid references public.students(id) on delete set null,
  family_id uuid references public.families(id) on delete set null,
  month text not null check (month ~ '^[0-9]{4}-[0-9]{2}$'),
  amount numeric(10,2) not null check (amount > 0),
  -- Har student ke hisse ka snapshot:
  -- [{"student_id":..,"student_name":..,"month":"2026-12",
  --   "amount_due":1500,"amount_paid":1500,"late_fee":0,
  --   "previous_balance":0}, ...]
  allocations jsonb not null default '[]'::jsonb,
  utr text,
  payer_name text,
  payer_mobile text,
  note text,
  status text not null default 'pending'
    check (status in ('pending','confirmed','rejected')),
  submitted_by uuid references public.profiles(id) on delete set null,
  confirmed_by uuid references public.profiles(id) on delete set null,
  confirmed_at timestamptz,
  family_group uuid,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (student_id is not null or family_id is not null)
);
create index if not exists idx_online_pay_status
  on public.online_payment_requests(status, created_at desc)
  where deleted_at is null;
create index if not exists idx_online_pay_student
  on public.online_payment_requests(student_id) where student_id is not null;
-- Ek UTR do baar confirm/pending na ho (rejected wala dobara aa sakta hai)
create unique index if not exists idx_online_pay_utr
  on public.online_payment_requests(utr)
  where utr is not null and utr <> '' and status <> 'rejected'
    and deleted_at is null;

alter table public.fees_payments
  add column if not exists payment_request_id
  uuid references public.online_payment_requests(id) on delete set null;

-- ---------- Helpers: portal student aur uske student ids ----------
create or replace function public.is_portal_student() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'student' and active);
$$;

create or replace function public.is_employee() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and active
                   and role in ('admin','principal','teacher','staff'));
$$;

-- Portal login ke student: seedha linked + usi family ke bhai-behen.
-- Iske alawa kisi aur student ka data RLS se dikhega hi nahi.
create or replace function public.my_student_ids() returns setof uuid
language sql security definer stable set search_path = public as $$
  select s.id from public.students s
  where s.deleted_at is null
    and (s.profile_id = auth.uid()
         or (s.family_id is not null and s.family_id in (
               select s2.family_id from public.students s2
               where s2.profile_id = auth.uid()
                 and s2.family_id is not null
                 and s2.deleted_at is null)));
$$;

create or replace function public.my_family_ids() returns setof uuid
language sql security definer stable set search_path = public as $$
  select distinct s.family_id from public.students s
  where s.profile_id = auth.uid() and s.family_id is not null
    and s.deleted_at is null;
$$;

-- ---------- Signup: student/parent email match ----------
-- desired_role='student' ho to pehle student record match hoga;
-- teacher/staff ho to pehle woh (purana vyavhaar). Ek email kai
-- student par ho to sab jud jayenge (parent ek login se sab dekhe).
create or replace function public.link_signup_profile(
  p_user uuid, p_email text, p_desired_role text default null)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_teacher public.teachers%rowtype;
  v_staff   public.staff%rowtype;
  v_student public.students%rowtype;
  v_rejected boolean;
  v_count int;
begin
  select rejected into v_rejected from public.profiles where id = p_user;
  if coalesce(v_rejected, false) then
    return 'rejected';
  end if;

  -- Student/parent: Admin ne student me portal email bhara hai?
  if p_desired_role = 'student' then
    select * into v_student from public.students
     where lower(coalesce(portal_email, '')) = lower(p_email)
       and active and deleted_at is null
       and (profile_id is null or profile_id = p_user)
     order by created_at limit 1;
    if found then
      insert into public.profiles (id, name, email, role, active, approved, rejected)
      values (p_user, v_student.name, p_email, 'student', true, true, false)
      on conflict (id) do update
        set name = excluded.name, email = excluded.email, role = 'student',
            active = true, approved = true, rejected = false;
      -- Isi email wale sab bhai-behen ek hi parent login se jud jayen
      update public.students set profile_id = p_user
       where lower(coalesce(portal_email, '')) = lower(p_email)
         and active and deleted_at is null
         and (profile_id is null or profile_id = p_user);
      return 'matched';
    end if;
    return 'pending';
  end if;

  -- Admin ne teacher add kiya hai is email se?
  select * into v_teacher from public.teachers
   where lower(coalesce(email, '')) = lower(p_email)
     and active and deleted_at is null
     and (profile_id is null or profile_id = p_user)
   order by created_at limit 1;
  if found then
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (p_user, v_teacher.name, p_email, 'teacher', true, true, false)
    on conflict (id) do update
      set name = excluded.name, email = excluded.email, role = 'teacher',
          active = true, approved = true, rejected = false;
    update public.teachers set profile_id = p_user where id = v_teacher.id;
    if to_regclass('public.profile_batches') is not null
       and to_regclass('public.batch_teachers') is not null then
      insert into public.profile_batches (profile_id, batch_id)
      select p_user, batch_id from public.batch_teachers
       where teacher_id = v_teacher.id
      on conflict do nothing;
    end if;
    return 'matched';
  end if;

  -- Admin ne staff add kiya hai is email se?
  select * into v_staff from public.staff
   where lower(coalesce(email, '')) = lower(p_email)
     and active and deleted_at is null
     and (profile_id is null or profile_id = p_user)
   order by created_at limit 1;
  if found then
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (p_user, v_staff.name, p_email, 'staff', true, true, false)
    on conflict (id) do update
      set name = excluded.name, email = excluded.email, role = 'staff',
          active = true, approved = true, rejected = false;
    update public.staff set profile_id = p_user where id = v_staff.id;
    return 'matched';
  end if;

  -- Teacher/staff chun kar aaya ho par email student ka nikle to bhi jodo
  select count(*) into v_count from public.students
   where lower(coalesce(portal_email, '')) = lower(p_email)
     and active and deleted_at is null
     and (profile_id is null or profile_id = p_user);
  if v_count > 0 then
    return public.link_signup_profile(p_user, p_email, 'student');
  end if;

  return 'pending';
end $$;

create or replace function public.claim_signup()
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_email text;
  v_name text;
  v_role text;
  v_result text;
begin
  if auth.uid() is null then
    return 'pending';
  end if;
  select email,
         nullif(trim(coalesce(raw_user_meta_data ->> 'name', '')), ''),
         coalesce(raw_user_meta_data ->> 'desired_role', 'teacher')
    into v_email, v_name, v_role
    from auth.users where id = auth.uid();
  if v_role not in ('teacher', 'staff', 'student') then
    v_role := 'teacher';
  end if;
  v_result := public.link_signup_profile(auth.uid(), v_email, v_role);
  if v_result = 'pending' then
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (auth.uid(), coalesce(v_name, v_email), v_email, v_role, false, false, false)
    on conflict (id) do update
      set email = excluded.email
      where public.profiles.approved = false
        and public.profiles.rejected = false;
  end if;
  return v_result;
end $$;

revoke all on function public.link_signup_profile(uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.claim_signup() to authenticated;

create or replace function public.handle_new_signup() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_role text := coalesce(new.raw_user_meta_data ->> 'desired_role', 'teacher');
  v_name text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'name', '')), '');
begin
  if v_role not in ('teacher', 'staff', 'student') then
    v_role := 'teacher';
  end if;
  if public.link_signup_profile(new.id, new.email, v_role) = 'pending' then
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (new.id, coalesce(v_name, new.email), new.email, v_role, false, false, false)
    on conflict (id) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists trg_handle_new_signup on auth.users;
create trigger trg_handle_new_signup
  after insert on auth.users
  for each row execute function public.handle_new_signup();

-- Purana 2-argument wala function hata do, warna 3-argument wale se
-- overload ambiguity hogi.
drop function if exists public.link_signup_profile(uuid, text);

-- Backup: khud sirf PENDING profile bana sake (student bhi),
-- Active/Admin karna mumkin nahi.
drop policy if exists profiles_self_signup_insert on public.profiles;
create policy profiles_self_signup_insert on public.profiles
  for insert to authenticated
  with check (id = auth.uid()
              and role in ('teacher', 'staff', 'student')
              and active = false
              and approved = false
              and rejected = false);

-- ---------- Online payment confirm (Admin, ek transaction me) ----------
-- Pending request ke har allocation ki alag fees entry banti hai —
-- family ek saath pay kare to bhi har student ke personal profile me
-- uska apna hissa/receipt dikhega. Dobara confirm nahi hoga.
create or replace function public.confirm_online_payment(p_request uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_req public.online_payment_requests%rowtype;
  v_item jsonb;
  v_group uuid;
  v_ids uuid[] := '{}';
  v_fee_id uuid;
  v_total numeric := 0;
  v_sid uuid;
begin
  if not public.is_admin() then
    raise exception 'Online payment sirf Admin/Principal confirm kar sakta hai';
  end if;
  select * into v_req from public.online_payment_requests
   where id = p_request and deleted_at is null for update;
  if not found then
    raise exception 'Payment request nahi mili';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'Ye payment pehle se % hai', v_req.status;
  end if;
  if jsonb_array_length(coalesce(v_req.allocations, '[]'::jsonb)) = 0 then
    raise exception 'Payment me kisi student ka hissa nahi hai';
  end if;
  v_group := case when jsonb_array_length(v_req.allocations) > 1
                  then gen_random_uuid() else null end;
  for v_item in select * from jsonb_array_elements(v_req.allocations) loop
    v_sid := (v_item ->> 'student_id')::uuid;
    if v_sid is null or not exists (
      select 1 from public.students s where s.id = v_sid
        and s.deleted_at is null
        and (s.id = v_req.student_id
             or (v_req.family_id is not null and s.family_id = v_req.family_id)
             or s.profile_id = v_req.submitted_by)) then
      raise exception 'Payment ka student request se mel nahi khata';
    end if;
    v_total := v_total + coalesce((v_item ->> 'amount_paid')::numeric, 0);
    insert into public.fees_payments
      (student_id, month, amount_due, amount_paid, late_fee,
       late_fee_waived, paid_on, method, collected_by, heads,
       previous_balance, family_group, payment_request_id, note)
    values
      (v_sid,
       coalesce(v_item ->> 'month', v_req.month),
       coalesce((v_item ->> 'amount_due')::numeric, 0),
       coalesce((v_item ->> 'amount_paid')::numeric, 0),
       coalesce((v_item ->> 'late_fee')::numeric, 0),
       false, current_date, 'upi', auth.uid(), '[]'::jsonb,
       coalesce((v_item ->> 'previous_balance')::numeric, 0),
       v_group, v_req.id,
       'Online UPI' || case when v_req.utr is not null and v_req.utr <> ''
                            then ' · UTR ' || v_req.utr else '' end)
    returning id into v_fee_id;
    v_ids := v_ids || v_fee_id;
  end loop;
  if abs(v_total - v_req.amount) > 0.01 then
    raise exception 'Hisson ka jod kul rakam se mel nahi khata';
  end if;
  update public.online_payment_requests
     set status = 'confirmed', confirmed_by = auth.uid(),
         confirmed_at = now(), family_group = v_group,
         updated_at = now()
   where id = v_req.id;
  return jsonb_build_object('fee_ids', to_jsonb(v_ids),
                            'family_group', v_group);
end $$;
revoke all on function public.confirm_online_payment(uuid)
  from public, anon;
grant execute on function public.confirm_online_payment(uuid)
  to authenticated;

-- ---------- Row Level Security ----------
alter table public.families enable row level security;
alter table public.online_payment_requests enable row level security;

-- Families: Admin+Principal sab; employee padhe (profile me naam);
-- portal sirf apni family. Banana/badlana Admin+Principal.
drop policy if exists families_select on public.families;
drop policy if exists families_insert on public.families;
drop policy if exists families_update on public.families;
drop policy if exists families_super_delete on public.families;
create policy families_select on public.families for select to authenticated
  using (public.is_employee() or id in (select public.my_family_ids()));
create policy families_insert on public.families for insert to authenticated
  with check (public.is_admin());
create policy families_update on public.families for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy families_super_delete on public.families for delete to authenticated
  using (public.is_super_admin());

-- Online payment: portal apni request bheje/dekhe (pending hi),
-- Admin+Principal sab dekhen aur confirm/reject karein.
drop policy if exists online_pay_select on public.online_payment_requests;
drop policy if exists online_pay_insert on public.online_payment_requests;
drop policy if exists online_pay_update on public.online_payment_requests;
drop policy if exists online_pay_super_delete on public.online_payment_requests;
create policy online_pay_select on public.online_payment_requests
  for select to authenticated
  using (public.is_admin()
         or submitted_by = auth.uid()
         or student_id in (select public.my_student_ids())
         or family_id in (select public.my_family_ids()));
create policy online_pay_insert on public.online_payment_requests
  for insert to authenticated
  with check (public.is_portal_student()
              and submitted_by = auth.uid()
              and status = 'pending'
              and (student_id in (select public.my_student_ids())
                   or family_id in (select public.my_family_ids())));
create policy online_pay_update on public.online_payment_requests
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy online_pay_super_delete on public.online_payment_requests
  for delete to authenticated
  using (public.is_super_admin());

-- ---------- Portal ke liye purani policies tang karo ----------
-- Student role ko employee wali chaudi policies na milein:
-- sirf apna (aur apni family ke bhai-behen ka) data.

-- Batches: employee sab; portal sirf apne student ke batch
drop policy if exists batches_select on public.batches;
create policy batches_select on public.batches for select to authenticated
  using (public.is_employee()
         or id in (select s.batch_id from public.students s
                   where s.id in (select public.my_student_ids())));

-- Teachers: employee sab; portal sirf apni timetable wale teacher
drop policy if exists teachers_select on public.teachers;
create policy teachers_select on public.teachers for select to authenticated
  using (public.is_employee()
         or (to_regclass('public.timetable') is not null and exists (
               select 1 from public.timetable tt
               join public.students s on s.batch_id = tt.batch_id
               where tt.teacher_id = teachers.id
                 and s.id in (select public.my_student_ids()))));
drop policy if exists batch_teachers_select on public.batch_teachers;
create policy batch_teachers_select on public.batch_teachers
  for select to authenticated
  using (public.is_employee());

-- Students: purani policy + portal apna/family
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or public.has_right('library_manage')
    or batch_id in (select public.my_batch_ids())
    or id in (select public.my_student_ids())));

-- Fees: Admin+Principal sab; portal sirf apni/apni family ki
drop policy if exists fees_admin_select on public.fees_payments;
create policy fees_admin_select on public.fees_payments for select to authenticated
  using (public.is_admin()
         or student_id in (select public.my_student_ids()));

-- Attendance: purani policy + portal apni
drop policy if exists attendance_select on public.attendance;
create policy attendance_select on public.attendance for select to authenticated
  using (public.is_active_user() and (
    public.is_admin()
    or batch_id in (select public.my_batch_ids())
    or student_id in (select public.my_student_ids())));

-- Gap / batch-change history: portal apni bhi dekhe (fees samajhne ke liye)
drop policy if exists student_gaps_select on public.student_gaps;
create policy student_gaps_select on public.student_gaps for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or student_id in (select public.my_student_ids())
    or exists (select 1 from public.students s
               where s.id = student_gaps.student_id
                 and s.batch_id in (select public.my_batch_ids()))));
drop policy if exists student_batch_changes_select on public.student_batch_changes;
create policy student_batch_changes_select on public.student_batch_changes
  for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or student_id in (select public.my_student_ids())
    or exists (select 1 from public.students s
               where s.id = student_batch_changes.student_id
                 and s.batch_id in (select public.my_batch_ids()))));

-- Tests/marks: portal sirf apne result wala test aur apne marks
drop policy if exists tests_select on public.tests;
create policy tests_select on public.tests for select to authenticated
  using (public.is_active_user() and (
    public.can_manage_batch(batch_id)
    or exists (select 1 from public.test_marks m
               where m.test_id = tests.id
                 and m.student_id in (select public.my_student_ids()))));
drop policy if exists test_marks_select on public.test_marks;
create policy test_marks_select on public.test_marks for select to authenticated
  using (public.is_active_user() and (
    student_id in (select public.my_student_ids())
    or exists (select 1 from public.tests t
               where t.id = test_marks.test_id
                 and public.can_manage_batch(t.batch_id))));

-- Timetable: employee sab; portal sirf apne batch ki
drop policy if exists timetable_select on public.timetable;
create policy timetable_select on public.timetable for select to authenticated
  using (public.is_employee()
         or batch_id in (select s.batch_id from public.students s
                         where s.id in (select public.my_student_ids())));

-- Notice: portal ko sirf sabke/student ke notice, teacher/staff wale nahi
drop policy if exists notices_select on public.notices;
create policy notices_select on public.notices for select to authenticated
  using (public.is_active_user() and (
    public.is_employee() or audience in ('all', 'students')));

-- Library: portal apna member record/seat aur apni library fees dekhe
drop policy if exists library_members_select on public.library_members;
create policy library_members_select on public.library_members
  for select to authenticated
  using (public.has_right('library_manage')
         or public.has_right('library_attendance')
         or student_id in (select public.my_student_ids()));
drop policy if exists library_payments_select on public.library_payments;
create policy library_payments_select on public.library_payments
  for select to authenticated
  using (public.has_right('library_manage')
         or exists (select 1 from public.library_members m
                    where m.id = library_payments.member_id
                      and m.student_id in (select public.my_student_ids())));
drop policy if exists library_settings_select on public.library_settings;
create policy library_settings_select on public.library_settings
  for select to authenticated
  using (public.has_right('library_manage')
         or public.has_right('library_attendance')
         or exists (select 1 from public.library_members m
                    where m.student_id in (select public.my_student_ids())));

-- Fee heads: employee padhe; portal ko nahi (due portal me hisab se aata hai)
drop policy if exists fee_heads_select on public.fee_heads;
create policy fee_heads_select on public.fee_heads for select to authenticated
  using (public.is_employee());

-- App settings: logo + academy UPI har active login ko (portal pay kare),
-- baaki settings sirf Admin+Principal; badalna sirf Admin.
drop policy if exists app_settings_select on public.app_settings;
create policy app_settings_select on public.app_settings for select to authenticated
  using (public.is_admin()
         or (key in ('academy_logo', 'academy_upi_id', 'academy_upi_name')
             and public.is_active_user()));

-- Purani chaudi "teacher select" policies student role ko bhi mil
-- jaati theen (permissive policies OR hoti hain) — unhe band karo,
-- warna portal dusro ka library/staff data dekh lega.
drop policy if exists books_teacher_select on public.books;
drop policy if exists book_issues_teacher_select on public.book_issues;
drop policy if exists library_members_teacher_select on public.library_members;
drop policy if exists library_payments_teacher_select on public.library_payments;
drop policy if exists library_payments_admin_select on public.library_payments;
drop policy if exists students_teacher_select on public.students;
drop policy if exists attendance_teacher_select on public.attendance;
drop policy if exists staff_select on public.staff;
create policy staff_select on public.staff for select to authenticated
  using (public.is_employee());
drop policy if exists fee_structures_select on public.fee_structures;
create policy fee_structures_select on public.fee_structures
  for select to authenticated
  using (public.is_employee());
drop policy if exists fees_teacher_select on public.fees_payments;
create policy fees_teacher_select on public.fees_payments
  for select to authenticated
  using (public.is_employee() and exists (
    select 1 from public.students s
    where s.id = student_id
      and s.batch_id in (select public.my_batch_ids())));

-- Likhne wali chaudi policies bhi band: student/parent sirf online
-- payment request bhej sakta hai, aur kuch nahi badal sakta.
drop policy if exists book_issues_teacher_insert on public.book_issues;
drop policy if exists book_issues_teacher_update on public.book_issues;
drop policy if exists library_payments_teacher_insert on public.library_payments;
drop policy if exists activity_insert on public.activity_log;
create policy activity_insert on public.activity_log
  for insert to authenticated
  with check (public.is_employee() and actor = auth.uid());
drop policy if exists leave_insert on public.leave_requests;
create policy leave_insert on public.leave_requests
  for insert to authenticated
  with check (public.is_employee()
              and (public.is_admin() or profile_id = auth.uid()));
drop policy if exists attendance_teacher_insert on public.attendance;
create policy attendance_teacher_insert on public.attendance
  for insert to authenticated
  with check (public.is_employee()
              and batch_id in (select public.my_batch_ids()));
drop policy if exists attendance_teacher_update on public.attendance;
create policy attendance_teacher_update on public.attendance
  for update to authenticated
  using (public.is_employee()
         and batch_id in (select public.my_batch_ids()))
  with check (public.is_employee()
              and batch_id in (select public.my_batch_ids()));
drop policy if exists fees_teacher_insert on public.fees_payments;
create policy fees_teacher_insert on public.fees_payments
  for insert to authenticated
  with check (public.is_employee() and exists (
    select 1 from public.students s
    where s.id = student_id
      and s.batch_id in (select public.my_batch_ids())));

-- Photo: employee sab; portal sirf academy logo aur apne/family
-- student ki photo (signed URL bhi isi policy se banta hai).
drop policy if exists photos_select on storage.objects;
create policy photos_select on storage.objects
  for select to authenticated
  using (bucket_id = 'photos' and (
    public.is_employee()
    or name like 'logo/%'
    or exists (select 1 from public.students s
               where s.photo_url = storage.objects.name
                 and s.id in (select public.my_student_ids()))));

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
