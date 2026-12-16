-- Tathagata PSC Academy — Staff Plus: teacher/staff poori jaankari,
-- practical salary (attendance + heads + advance/loan ledger) aur
-- Library teacher rights — 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, teachers, staff,
-- staff_private, staff_payments, library_*, books, book_issues,
-- attendance, profile_batches, is_admin = Admin+Principal,
-- is_super_admin = sirf Admin, is_active_user, is_staff).
--
-- eSkooly se aage kya hai:
-- * Teacher (teaching) aur Non-Teaching staff dono ki poori jaankari:
--   qualification, experience, DOB, gender, address, joining date,
--   full/part time. Salary teachers ki bhi (teacher_private).
-- * Aadhaar/ID no, bank/UPI aur emergency contact PRIVATE table me —
--   sirf Admin ko dikhega, Principal/Teacher/Staff ko bhi nahi (RLS).
-- * Salary: base salary, allowance/deduction heads (jsonb), absent
--   katauti, advance/loan recovery, payment mode, partial payment.
-- * Advance/Loan ledger (employee_advances): advance do, har mahine
--   kitna katna hai tay karo, baki balance apne aap dikhega.
-- * Library rights: User/Rights me tick — Library manage (member/seat/
--   books/issue/library fees collect), Library attendance. Student
--   attendance batch-wise pehle se hai (profile_batches). Tick wala
--   teacher sirf wahi dekhega — UI + RLS dono.
-- * Library attendance ki apni table (library_attendance).
-- Migration na chala ho to app tootta nahi — naye hisso par notice
-- aayega, purana salary/library kaam chalta rahega.

-- ---------- Teacher / Staff: poori jaankari ----------
alter table public.teachers add column if not exists qualification text;
alter table public.teachers add column if not exists experience text;
alter table public.teachers add column if not exists dob date;
alter table public.teachers add column if not exists gender text;
alter table public.teachers add column if not exists address text;
alter table public.teachers add column if not exists joining_date date;
alter table public.teachers add column if not exists employment_type text
  check (employment_type is null or employment_type in ('full_time','part_time'));

alter table public.staff add column if not exists qualification text;
alter table public.staff add column if not exists experience text;
alter table public.staff add column if not exists dob date;
alter table public.staff add column if not exists gender text;
alter table public.staff add column if not exists address text;
alter table public.staff add column if not exists employment_type text
  check (employment_type is null or employment_type in ('full_time','part_time'));
-- staff.joining_date pehle se hai

-- ---------- Private jaankari: sirf Admin ----------
-- Teacher ki salary + bank/UPI + Aadhaar/ID + emergency contact
create table if not exists public.teacher_private (
  teacher_id uuid primary key references public.teachers(id) on delete cascade,
  monthly_salary numeric(10,2) not null default 0,
  id_no text,                           -- Aadhaar / ID number (optional)
  bank_name text,
  bank_account text,
  bank_ifsc text,
  upi_id text,
  emergency_name text,
  emergency_mobile text,
  note text,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Staff private me bhi wahi khane jodo
alter table public.staff_private add column if not exists id_no text;
alter table public.staff_private add column if not exists bank_name text;
alter table public.staff_private add column if not exists bank_account text;
alter table public.staff_private add column if not exists bank_ifsc text;
alter table public.staff_private add column if not exists upi_id text;
alter table public.staff_private add column if not exists emergency_name text;
alter table public.staff_private add column if not exists emergency_mobile text;

alter table public.teacher_private enable row level security;
drop policy if exists teacher_private_super_all on public.teacher_private;
create policy teacher_private_super_all on public.teacher_private for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
-- staff_private pehle se sirf Admin hai (staff_private_super_all)

-- ---------- Salary payment: teacher bhi, poora breakdown ----------
-- Ek hi table teaching + non-teaching dono ke liye: staff_id YA teacher_id.
alter table public.staff_payments
  add column if not exists teacher_id uuid references public.teachers(id) on delete cascade;
alter table public.staff_payments alter column staff_id drop not null;
alter table public.staff_payments add column if not exists base_amount numeric(10,2);
alter table public.staff_payments
  add column if not exists absent_deduction numeric(10,2) not null default 0;
alter table public.staff_payments
  add column if not exists advance_recovery numeric(10,2) not null default 0;
alter table public.staff_payments add column if not exists heads jsonb;
create index if not exists idx_staff_payments_teacher
  on public.staff_payments(teacher_id, month) where teacher_id is not null;
-- Ek payment ek hi vyakti ka ho (purani rows me staff_id hai, sahi rahenge)
alter table public.staff_payments drop constraint if exists staff_payments_one_person;
alter table public.staff_payments add constraint staff_payments_one_person
  check ((staff_id is not null) <> (teacher_id is not null));

-- ---------- Advance / Loan ledger ----------
create table if not exists public.employee_advances (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid references public.teachers(id) on delete cascade,
  staff_id uuid references public.staff(id) on delete cascade,
  amount numeric(10,2) not null check (amount > 0),
  given_on date not null default current_date,
  monthly_recovery numeric(10,2) not null default 0 check (monthly_recovery >= 0),
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  note text,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((staff_id is not null) <> (teacher_id is not null))
);
create index if not exists idx_employee_advances_teacher
  on public.employee_advances(teacher_id) where teacher_id is not null;
create index if not exists idx_employee_advances_staff
  on public.employee_advances(staff_id) where staff_id is not null;
-- Salary se katauti kis advance ki hai
alter table public.staff_payments
  add column if not exists advance_id uuid references public.employee_advances(id) on delete set null;
-- Advance dete samay jo payment entry banti hai, woh bhi ledger se judi rahe
alter table public.staff_payments
  add column if not exists advance_ledger_id uuid references public.employee_advances(id) on delete set null;

alter table public.employee_advances enable row level security;
drop policy if exists employee_advances_super_all on public.employee_advances;
create policy employee_advances_super_all on public.employee_advances for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
-- staff_payments pehle se sirf Admin hai (staff_payments_super_all)

-- ---------- Library teacher rights (tick wale) ----------
create table if not exists public.profile_rights (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  right_name text not null check (right_name in ('library_manage','library_attendance')),
  created_at timestamptz not null default now(),
  primary key (profile_id, right_name)
);
alter table public.profile_rights enable row level security;
-- Apne right khud dekho; Admin sabke dekhe. Right dena/badlana sirf Admin.
drop policy if exists profile_rights_select on public.profile_rights;
drop policy if exists profile_rights_super_insert on public.profile_rights;
drop policy if exists profile_rights_super_update on public.profile_rights;
drop policy if exists profile_rights_super_delete on public.profile_rights;
create policy profile_rights_select on public.profile_rights for select to authenticated
  using (profile_id = auth.uid() or public.is_super_admin());
create policy profile_rights_super_insert on public.profile_rights for insert to authenticated
  with check (public.is_super_admin());
create policy profile_rights_super_update on public.profile_rights for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy profile_rights_super_delete on public.profile_rights for delete to authenticated
  using (public.is_super_admin());

-- Admin + Principal ko sab apne aap; baaki ko sirf tick wala right
create or replace function public.has_right(p_right text) returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.profile_rights pr
    join public.profiles p on p.id = pr.profile_id
    where pr.profile_id = auth.uid()
      and pr.right_name = p_right
      and p.active);
$$;

-- ---------- Library attendance ----------
create table if not exists public.library_attendance (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.library_members(id) on delete cascade,
  date date not null default current_date,
  status text not null check (status in ('present','absent','leave')),
  marked_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (member_id, date)
);
create index if not exists idx_library_attendance_date
  on public.library_attendance(date, member_id);
alter table public.library_attendance enable row level security;
drop policy if exists library_attendance_select on public.library_attendance;
drop policy if exists library_attendance_insert on public.library_attendance;
drop policy if exists library_attendance_update on public.library_attendance;
drop policy if exists library_attendance_super_delete on public.library_attendance;
create policy library_attendance_select on public.library_attendance for select to authenticated
  using (public.has_right('library_attendance'));
create policy library_attendance_insert on public.library_attendance for insert to authenticated
  with check (public.has_right('library_attendance'));
create policy library_attendance_update on public.library_attendance for update to authenticated
  using (public.has_right('library_attendance'))
  with check (public.has_right('library_attendance'));
create policy library_attendance_super_delete on public.library_attendance for delete to authenticated
  using (public.is_super_admin());

-- ---------- Library RLS: tick wala hi manage kare ----------
-- Pehle har login wala member/books dekh sakta tha aur fees/issue kar
-- sakta tha. Ab: Admin + Principal sab, baaki sirf library_manage tick
-- wala. Library attendance tick wale ko member ke naam dikhenge.
drop policy if exists library_members_teacher_select on public.library_members;
drop policy if exists library_members_select on public.library_members;
drop policy if exists library_members_admin_insert on public.library_members;
drop policy if exists library_members_admin_update on public.library_members;
drop policy if exists library_members_insert on public.library_members;
drop policy if exists library_members_update on public.library_members;
create policy library_members_select on public.library_members for select to authenticated
  using (public.has_right('library_manage') or public.has_right('library_attendance'));
create policy library_members_insert on public.library_members for insert to authenticated
  with check (public.has_right('library_manage'));
create policy library_members_update on public.library_members for update to authenticated
  using (public.has_right('library_manage'))
  with check (public.has_right('library_manage'));
-- delete (permanent) pehle se sirf Admin hai

drop policy if exists books_teacher_select on public.books;
drop policy if exists books_select on public.books;
drop policy if exists books_admin_insert on public.books;
drop policy if exists books_admin_update on public.books;
drop policy if exists books_insert on public.books;
drop policy if exists books_update on public.books;
create policy books_select on public.books for select to authenticated
  using (public.has_right('library_manage'));
create policy books_insert on public.books for insert to authenticated
  with check (public.has_right('library_manage'));
create policy books_update on public.books for update to authenticated
  using (public.has_right('library_manage'))
  with check (public.has_right('library_manage'));

drop policy if exists book_issues_teacher_select on public.book_issues;
drop policy if exists book_issues_teacher_insert on public.book_issues;
drop policy if exists book_issues_teacher_update on public.book_issues;
drop policy if exists book_issues_select on public.book_issues;
drop policy if exists book_issues_admin_insert on public.book_issues;
drop policy if exists book_issues_admin_update on public.book_issues;
drop policy if exists book_issues_insert on public.book_issues;
drop policy if exists book_issues_update on public.book_issues;
create policy book_issues_select on public.book_issues for select to authenticated
  using (public.has_right('library_manage'));
create policy book_issues_insert on public.book_issues for insert to authenticated
  with check (public.has_right('library_manage'));
create policy book_issues_update on public.book_issues for update to authenticated
  using (public.has_right('library_manage'))
  with check (public.has_right('library_manage'));

-- Library fees collect bhi manage tick wala karega; purani entry
-- badalna Admin/Principal, permanent delete sirf Admin (pehle jaisa)
drop policy if exists library_payments_teacher_select on public.library_payments;
drop policy if exists library_payments_teacher_insert on public.library_payments;
drop policy if exists library_payments_admin_select on public.library_payments;
drop policy if exists library_payments_admin_insert on public.library_payments;
drop policy if exists library_payments_select on public.library_payments;
drop policy if exists library_payments_insert on public.library_payments;
create policy library_payments_select on public.library_payments for select to authenticated
  using (public.has_right('library_manage'));
create policy library_payments_insert on public.library_payments for insert to authenticated
  with check (public.has_right('library_manage'));
-- library_payments_admin_update / super_delete pehle se hain

-- Library setting (seat/fees/samay) manage/attendance wale ko dikhe,
-- badalna sirf Admin (library_settings_super_all pehle se hai)
drop policy if exists library_settings_select on public.library_settings;
create policy library_settings_select on public.library_settings for select to authenticated
  using (public.has_right('library_manage') or public.has_right('library_attendance'));

-- Library member ko academy student se jodne ke liye manage wale ko
-- student list dikhe (baaki teacher ko sirf apne batch ke, pehle jaisa)
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or public.has_right('library_manage')
    or batch_id in (select public.my_batch_ids())));

-- ---------- Joining letter ke Terms & Conditions ----------
-- Admin Settings me terms badal sakta hai, save rahenge. Teacher/staff
-- add hone par joining/appointment letter inhi terms ke saath banta hai.
create table if not exists public.app_settings (
  key text primary key,
  value text,
  updated_at timestamptz not null default now()
);
alter table public.app_settings enable row level security;
drop policy if exists app_settings_select on public.app_settings;
drop policy if exists app_settings_super_insert on public.app_settings;
drop policy if exists app_settings_super_update on public.app_settings;
drop policy if exists app_settings_super_delete on public.app_settings;
create policy app_settings_select on public.app_settings for select to authenticated
  using (public.is_admin());
create policy app_settings_super_insert on public.app_settings for insert to authenticated
  with check (public.is_super_admin());
create policy app_settings_super_update on public.app_settings for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy app_settings_super_delete on public.app_settings for delete to authenticated
  using (public.is_super_admin());
insert into public.app_settings (key, value) values ('joining_terms',
'समय पर academy आना होगा और अपने batch की class समय से शुरू करनी होगी।
अपने batch की attendance रोज़ लगानी होगी और fees की जानकारी सही रखनी होगी।
छुट्टी लेनी हो तो पहले से बताना होगा, ताकि class का दूसरा इंतज़ाम हो सके।
Student और parents की जानकारी (नाम, mobile, fees) academy के बाहर किसी को नहीं देनी है।
Academy की किताबें, copy और सामान संभालकर रखना होगा।
काम छोड़ना हो तो कम से कम 15 दिन पहले बताना होगा, ताकि batch का इंतज़ाम हो सके।
Salary हर महीने तय तारीख़ के आसपास दी जाएगी; advance लिया हो तो वह salary से कटेगा।')
on conflict (key) do nothing;

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
