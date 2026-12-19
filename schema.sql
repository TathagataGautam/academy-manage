-- Tathagata PSC Academy Management System — Phase 1 schema
-- Supabase SQL Editor me poora paste karke Run karo. Ek hi baar chalana hai.
-- Dobara chalane par "already exists" error aa sakta hai — data ko nuksan nahi hoga.

create extension if not exists pgcrypto;

-- ---------- Tables ----------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  role text not null check (role in ('admin','teacher','staff')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.batches (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  timing text,
  days text,
  fee_amount numeric(10,2) not null default 0,
  monthly_fee numeric(10,2) not null default 0,  -- mahine ki fees, pre-fill ke liye (schema_fees_prefill.sql)
  subjects jsonb not null default '[]'::jsonb,  -- batch ke subject [{"name":"Maths","max":50}] (schema_batch_subjects.sql)
  fee_cycle text not null default 'monthly' check (fee_cycle in ('monthly','yearly')),
  start_date date,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.teachers (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid references public.profiles(id) on delete set null,
  name text not null,
  mobile text,
  email text,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.batch_teachers (
  batch_id uuid not null references public.batches(id) on delete cascade,
  teacher_id uuid not null references public.teachers(id) on delete cascade,
  primary key (batch_id, teacher_id)
);

create table public.students (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  parent_name text,
  mobile text,
  class_name text,
  batch_id uuid references public.batches(id) on delete set null,
  admission_date date default current_date,
  fee_amount numeric(10,2),            -- null = batch ki fees lagegi
  address text,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.fee_structures (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid references public.batches(id) on delete cascade,
  amount numeric(10,2) not null,
  due_day int not null default 7 check (due_day between 1 and 28),
  late_fee numeric(10,2) not null default 100,
  note text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create sequence public.receipt_seq;

create table public.fees_payments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  month text not null,                  -- 'YYYY-MM'
  amount_due numeric(10,2) not null default 0,
  amount_paid numeric(10,2) not null default 0,
  late_fee numeric(10,2) not null default 0,
  late_fee_waived boolean not null default false,
  paid_on date not null default current_date,
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  receipt_no text unique,
  note text,
  collected_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.set_receipt_no() returns trigger
language plpgsql as $$
begin
  if new.receipt_no is null then
    new.receipt_no := 'TPA-' || to_char(new.paid_on,'YYYY') || '-' ||
                      lpad(nextval('public.receipt_seq')::text, 3, '0');
  end if;
  return new;
end $$;

create trigger trg_receipt before insert on public.fees_payments
for each row execute function public.set_receipt_no();

create table public.attendance (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  batch_id uuid references public.batches(id) on delete set null,
  date date not null default current_date,
  status text not null check (status in ('present','absent','leave')),
  marked_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (student_id, date)
);

create table public.activity_log (
  id uuid primary key default gen_random_uuid(),
  actor uuid references public.profiles(id),
  actor_name text,
  action text not null,                 -- insert / update / delete / restore
  table_name text not null,
  record_id uuid,
  description text,
  before_data jsonb,
  after_data jsonb,
  undone boolean not null default false,
  created_at timestamptz not null default now()
);

create index idx_students_batch on public.students(batch_id) where deleted_at is null;
create index idx_attendance_date on public.attendance(date, batch_id);
create index idx_fees_month on public.fees_payments(month, student_id);
create index idx_activity_created on public.activity_log(created_at desc);

-- ---------- Helper functions (RLS ke liye) ----------
create or replace function public.is_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'admin' and active);
$$;

create or replace function public.is_active_user() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and active);
$$;

-- Teacher ke apne batch ids
create or replace function public.my_batch_ids() returns setof uuid
language sql security definer stable set search_path = public as $$
  select bt.batch_id from public.batch_teachers bt
  join public.teachers t on t.id = bt.teacher_id
  where t.profile_id = auth.uid() and t.active and t.deleted_at is null;
$$;

-- ---------- Row Level Security ----------
alter table public.profiles       enable row level security;
alter table public.batches        enable row level security;
alter table public.teachers       enable row level security;
alter table public.batch_teachers enable row level security;
alter table public.students       enable row level security;
alter table public.fee_structures enable row level security;
alter table public.fees_payments  enable row level security;
alter table public.attendance     enable row level security;
alter table public.activity_log   enable row level security;

-- Profiles: apna profile dekho; admin sab
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());
create policy profiles_admin_all on public.profiles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Batches: active user padh sakta hai; badlav sirf admin
create policy batches_select on public.batches for select to authenticated
  using (public.is_active_user());
create policy batches_admin_all on public.batches for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Teachers: active user padh sakta hai; badlav sirf admin
create policy teachers_select on public.teachers for select to authenticated
  using (public.is_active_user());
create policy teachers_admin_all on public.teachers for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy batch_teachers_select on public.batch_teachers for select to authenticated
  using (public.is_active_user());
create policy batch_teachers_admin_all on public.batch_teachers for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Students: admin sab; teacher sirf apne batch ke student padhe
create policy students_admin_all on public.students for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy students_teacher_select on public.students for select to authenticated
  using (public.is_active_user() and batch_id in (select public.my_batch_ids()));

-- Fee structures: padhna sab active user; badlav admin
create policy fee_structures_select on public.fee_structures for select to authenticated
  using (public.is_active_user());
create policy fee_structures_admin_all on public.fee_structures for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Fees: admin sab; teacher apne batch ke student ki fees dekhe + nayi entry kare
-- (purani entry badalna/mitana teacher nahi kar payega)
create policy fees_admin_all on public.fees_payments for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy fees_teacher_select on public.fees_payments for select to authenticated
  using (public.is_active_user() and exists (
    select 1 from public.students s
    where s.id = student_id and s.batch_id in (select public.my_batch_ids())));
create policy fees_teacher_insert on public.fees_payments for insert to authenticated
  with check (public.is_active_user() and exists (
    select 1 from public.students s
    where s.id = student_id and s.batch_id in (select public.my_batch_ids())));

-- Attendance: admin sab; teacher apne batch ki attendance dekhe, lagaye, sudhare
create policy attendance_admin_all on public.attendance for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy attendance_teacher_select on public.attendance for select to authenticated
  using (public.is_active_user() and batch_id in (select public.my_batch_ids()));
create policy attendance_teacher_insert on public.attendance for insert to authenticated
  with check (public.is_active_user() and batch_id in (select public.my_batch_ids()));
create policy attendance_teacher_update on public.attendance for update to authenticated
  using (public.is_active_user() and batch_id in (select public.my_batch_ids()))
  with check (public.is_active_user() and batch_id in (select public.my_batch_ids()));

-- Activity log: apna kaam likho; admin sab dekhe, teacher apna
create policy activity_insert on public.activity_log for insert to authenticated
  with check (public.is_active_user() and actor = auth.uid());
create policy activity_select on public.activity_log for select to authenticated
  using (public.is_admin() or actor = auth.uid());
create policy activity_update on public.activity_log for update to authenticated
  using (public.is_admin() or actor = auth.uid())
  with check (public.is_admin() or actor = auth.uid());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ============================================================
-- Library Management (Phase 1.5) — fresh install me ye bhi chalega.
-- Purane project me sirf schema_library.sql chalana hai, poora schema.sql dobara nahi.
-- ============================================================
-- Library settings: ek hi row (id=1). total_seats khali rakha hai —
-- app me Library tab se kul seat bharni hai (12 Dec 2026 ko sirf 2 seat bachi thi, kul sankhya maloom nahi).
create table public.library_settings (
  id int primary key check (id = 1),
  total_seats int check (total_seats is null or total_seats > 0),
  fee_amount numeric(10,2) not null default 500,
  timing text not null default 'सुबह 6 बजे – रात 1 बजे',
  updated_at timestamptz not null default now()
);
insert into public.library_settings (id) values (1);

create table public.library_members (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  mobile text,
  student_id uuid references public.students(id) on delete set null,  -- academy student ho to jodo, bahar wala ho to khali
  seat_no int check (seat_no is null or seat_no > 0),
  start_date date not null default current_date,
  fee_amount numeric(10,2) not null default 500,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Ek seat par ek hi Active member
create unique index idx_library_seat_unique on public.library_members(seat_no)
  where seat_no is not null and active and deleted_at is null;

create table public.library_payments (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.library_members(id) on delete cascade,
  month text not null,                  -- 'YYYY-MM'
  amount numeric(10,2) not null default 500,
  paid_on date not null default current_date,
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  receipt_no text unique,
  collected_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now()
);
-- Receipt number fees wala hi sequence (TPA-2026-001...) — set_receipt_no Phase 1 se hai
create trigger trg_library_receipt before insert on public.library_payments
for each row execute function public.set_receipt_no();

create table public.books (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  author text,
  category text,                        -- exam/category: CGPSC, Navodaya, Sainik, Prayas...
  copies int not null default 1 check (copies >= 0),
  available int not null default 1 check (available >= 0),
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.book_issues (
  id uuid primary key default gen_random_uuid(),
  book_id uuid not null references public.books(id) on delete cascade,
  member_id uuid not null references public.library_members(id) on delete cascade,
  issue_date date not null default current_date,
  due_date date not null,
  return_date date,
  status text not null default 'issued' check (status in ('issued','returned')),
  issued_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now()
);

create index idx_library_members_active on public.library_members(active) where deleted_at is null;
create index idx_library_payments_month on public.library_payments(month, member_id);
create index idx_book_issues_open on public.book_issues(status, due_date) where deleted_at is null;

-- Book ki available copies issue/return par apne aap sahi rakho
create or replace function public.recalc_book_available() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('UPDATE','DELETE') and old.book_id is not null then
    update public.books b set available = greatest(b.copies - (
      select count(*) from public.book_issues i
      where i.book_id = b.id and i.status = 'issued' and i.deleted_at is null), 0)
    where b.id = old.book_id;
  end if;
  if tg_op in ('INSERT','UPDATE') and new.book_id is not null
     and (tg_op = 'INSERT' or new.book_id is distinct from old.book_id) then
    update public.books b set available = greatest(b.copies - (
      select count(*) from public.book_issues i
      where i.book_id = b.id and i.status = 'issued' and i.deleted_at is null), 0)
    where b.id = new.book_id;
  end if;
  return coalesce(new, old);
end $$;
create trigger trg_book_available after insert or update or delete on public.book_issues
for each row execute function public.recalc_book_available();

-- ---------- Row Level Security ----------
alter table public.library_settings enable row level security;
alter table public.library_members  enable row level security;
alter table public.library_payments enable row level security;
alter table public.books            enable row level security;
alter table public.book_issues      enable row level security;

-- Settings: padhna sab active user; badlav sirf admin
create policy library_settings_select on public.library_settings for select to authenticated
  using (public.is_active_user());
create policy library_settings_admin_all on public.library_settings for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Members: admin sab; teacher sirf dekhe
create policy library_members_admin_all on public.library_members for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy library_members_teacher_select on public.library_members for select to authenticated
  using (public.is_active_user());

-- Library fees: admin sab; teacher dekhe + nayi entry kare (purani badalna/mitana nahi)
create policy library_payments_admin_all on public.library_payments for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy library_payments_teacher_select on public.library_payments for select to authenticated
  using (public.is_active_user());
create policy library_payments_teacher_insert on public.library_payments for insert to authenticated
  with check (public.is_active_user());

-- Books: admin sab; teacher sirf dekhe
create policy books_admin_all on public.books for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy books_teacher_select on public.books for select to authenticated
  using (public.is_active_user());

-- Issue/return: admin sab; teacher issue kare aur return lagaye
create policy book_issues_admin_all on public.book_issues for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy book_issues_teacher_select on public.book_issues for select to authenticated
  using (public.is_active_user());
create policy book_issues_teacher_insert on public.book_issues for insert to authenticated
  with check (public.is_active_user());
create policy book_issues_teacher_update on public.book_issues for update to authenticated
  using (public.is_active_user()) with check (public.is_active_user());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ============================================================
-- Non-Teaching Staff (Phase 1.6) — fresh install me ye bhi chalega.
-- Purane project me sirf schema_staff.sql chalana hai, poora schema.sql dobara nahi.
-- ============================================================
-- Tathagata PSC Academy — Non-Teaching Staff (Phase 1.6) migration
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Phase 1 schema (profiles/is_admin/is_active_user/set_receipt_no) pehle chala hona chahiye.
-- Salary jaan-bujhkar alag staff_private table me hai: teacher/staff login ko
-- staff ki basic list dikhegi, par salary aur salary payment sirf Admin ko.

-- Librarian/clerk jaise staff ko limited login mil sake, isliye profiles me 'staff' role jodo
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','teacher','staff'));

create or replace function public.is_staff() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'staff' and active);
$$;

-- Staff ki basic jaankari (salary isme NAHI hai)
create table public.staff (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid references public.profiles(id) on delete set null,  -- login ho to jodo, na ho to khali
  name text not null,
  post text,                            -- peon, safai, clerk, librarian, guard, driver, other — editable text
  mobile text,
  email text,
  joining_date date default current_date,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Salary — sirf Admin (RLS neeche)
create table public.staff_private (
  staff_id uuid primary key references public.staff(id) on delete cascade,
  monthly_salary numeric(10,2) not null default 0,
  note text,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.staff_attendance (
  id uuid primary key default gen_random_uuid(),
  staff_id uuid not null references public.staff(id) on delete cascade,
  date date not null default current_date,
  status text not null check (status in ('present','absent','leave','half_day')),
  marked_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (staff_id, date)
);

-- Salary / advance payment — sirf Admin (RLS neeche)
create table public.staff_payments (
  id uuid primary key default gen_random_uuid(),
  staff_id uuid not null references public.staff(id) on delete cascade,
  month text not null,                  -- 'YYYY-MM' jis mahine ki salary hai
  type text not null default 'salary' check (type in ('salary','advance')),
  amount numeric(10,2) not null default 0,
  paid_on date not null default current_date,
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  receipt_no text unique,
  note text,
  paid_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now()
);
-- Receipt number fees wala hi sequence (TPA-2026-001...) — set_receipt_no Phase 1 se hai
create trigger trg_staff_receipt before insert on public.staff_payments
for each row execute function public.set_receipt_no();

create index idx_staff_active on public.staff(active) where deleted_at is null;
create index idx_staff_attendance_date on public.staff_attendance(date, staff_id);
create index idx_staff_payments_month on public.staff_payments(month, staff_id);

-- ---------- Row Level Security ----------
alter table public.staff            enable row level security;
alter table public.staff_private    enable row level security;
alter table public.staff_attendance enable row level security;
alter table public.staff_payments   enable row level security;

-- Staff basic list: admin sab; teacher/staff login sirf dekhe (salary is table me hai hi nahi)
create policy staff_admin_all on public.staff for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy staff_select on public.staff for select to authenticated
  using (public.is_active_user());

-- Salary: sirf Admin — teacher/staff ke liye koi policy nahi = kuch nahi dikhega
create policy staff_private_admin_all on public.staff_private for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Staff attendance: admin sab; staff login (clerk/librarian) attendance lagaye/sudhare;
-- teacher sirf dekhe
create policy staff_attendance_admin_all on public.staff_attendance for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy staff_attendance_select on public.staff_attendance for select to authenticated
  using (public.is_active_user());
create policy staff_attendance_staff_insert on public.staff_attendance for insert to authenticated
  with check (public.is_staff());
create policy staff_attendance_staff_update on public.staff_attendance for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- Salary/advance payment: sirf Admin
create policy staff_payments_admin_all on public.staff_payments for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ============================================================
-- Teacher Attendance (Phase 1.7) — fresh install me ye bhi chalega.
-- Purane project me sirf schema_teacher_attendance.sql chalana hai,
-- poora schema.sql dobara nahi.
-- Teaching + Non-Teaching attendance app me ek hi screen par lagegi.
-- ============================================================
create table public.teacher_attendance (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.teachers(id) on delete cascade,
  date date not null default current_date,
  status text not null check (status in ('present','absent','leave','half_day')),
  marked_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (teacher_id, date)
);

create index idx_teacher_attendance_date on public.teacher_attendance(date, teacher_id);

alter table public.teacher_attendance enable row level security;

create policy teacher_attendance_admin_all on public.teacher_attendance for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy teacher_attendance_select on public.teacher_attendance for select to authenticated
  using (public.is_active_user());
create policy teacher_attendance_staff_insert on public.teacher_attendance for insert to authenticated
  with check (public.is_staff());
create policy teacher_attendance_staff_update on public.teacher_attendance for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- ============================================================
-- Principal / Admin roles (Phase 1.8) — fresh install me ye bhi chalega.
-- Purane project me sirf schema_principal.sql chalana hai,
-- poora schema.sql dobara nahi.
-- ============================================================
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


-- ============================================================
-- Admin sabse upar (Phase 1.9) — fresh install me ye bhi chalega.
-- Ye upar wale Phase 1.8 (Principal > Admin) ko ulta karta hai:
-- ab Admin sabse upar hai, Principal usse neeche.
-- Purane project me sirf schema_admin_super.sql chalana hai,
-- pura schema.sql dobara mat chalana.
-- ============================================================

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

-- ===== Student extra fields (16 Dec 2026) =====
alter table public.students add column if not exists admission_no text;
alter table public.students add column if not exists father_name text;
alter table public.students add column if not exists mother_name text;
alter table public.students add column if not exists father_mobile text;
alter table public.students add column if not exists mother_mobile text;
alter table public.students add column if not exists father_occupation text;
alter table public.students add column if not exists mother_occupation text;
alter table public.students add column if not exists dob date;
alter table public.students add column if not exists gender text;
alter table public.students add column if not exists religion text;
alter table public.students add column if not exists category text;
alter table public.students add column if not exists discount numeric(10,2) not null default 0;
create unique index if not exists idx_students_admission_no
  on public.students(admission_no) where admission_no is not null and deleted_at is null;

-- ===== Hisab: Session + Income + Expense (16 Dec 2026) =====
-- Poora migration schema_hisab.sql me hai; fresh install ke liye wahi yahan bhi hai.
-- Tathagata PSC Academy — Hisab: Session + Income + Expense (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema (profiles, is_admin = Admin+Principal, is_super_admin = sirf Admin) chale hone chahiye.
--
-- Soch:
-- * Session/year ka hisab alag — purana session band, naya session shuru.
-- * Fees aur Library fees ki income app khud fees_payments / library_payments se
--   jodta hai (dohri entry nahi). income_entries sirf manual income ke liye hai
--   (admission, purani fees, aur koi aamdani).
-- * Salary ka kharcha app staff_payments se khud jodta hai (sirf Admin ko).
--   expenses me salary category bhi hai (teacher ki salary jaise kharche ke liye)
--   par woh sirf Admin ko dikhegi — Principal ko nahi.
-- * Permanent (recurring) kharcha: recurring_expenses me ek baar likho,
--   phir har mahine ek tap se us mahine ki entry ban jayegi, duplicate nahi hoga.

-- ---------- Sessions ----------
create table if not exists public.sessions (
  id uuid primary key default gen_random_uuid(),
  name text not null,                    -- jaise '2026-27'
  start_date date not null,
  end_date date,
  is_current boolean not null default false,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_date is null or end_date >= start_date)
);
-- Ek samay par ek hi current session
create unique index if not exists idx_sessions_one_current
  on public.sessions(is_current) where is_current and deleted_at is null;

-- Pehla current session (April–March wala saal). Naam/taarikh app se badal sakte ho.
insert into public.sessions (name, start_date, end_date, is_current)
select case when extract(month from current_date) >= 4
  then extract(year from current_date)::int || '-' || right((extract(year from current_date)::int + 1)::text, 2)
  else (extract(year from current_date)::int - 1) || '-' || right(extract(year from current_date)::text, 2) end,
  case when extract(month from current_date) >= 4
    then make_date(extract(year from current_date)::int, 4, 1)
    else make_date(extract(year from current_date)::int - 1, 4, 1) end,
  case when extract(month from current_date) >= 4
    then make_date(extract(year from current_date)::int + 1, 3, 31)
    else make_date(extract(year from current_date)::int, 3, 31) end,
  true
where not exists (select 1 from public.sessions where deleted_at is null);

-- ---------- Manual income ----------
create table if not exists public.income_entries (
  id uuid primary key default gen_random_uuid(),
  date date not null default current_date,
  category text not null default 'other'
    check (category in ('fees','library','admission','other')),
  amount numeric(10,2) not null check (amount > 0),
  note text,
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  session_id uuid references public.sessions(id) on delete set null,
  created_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Permanent / recurring kharcha ----------
create table if not exists public.recurring_expenses (
  id uuid primary key default gen_random_uuid(),
  name text not null,                    -- jaise 'Academy ka kiraya'
  category text not null default 'other',-- rent/salary/electricity/internet/printing/other ya apna likha
  amount numeric(10,2) not null check (amount > 0),
  day_of_month int not null default 1 check (day_of_month between 1 and 28),
  paid_to text,
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  note text,
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Expenses ----------
create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  date date not null default current_date,
  category text not null default 'other',-- rent/salary/electricity/internet/printing/other ya apna likha
  amount numeric(10,2) not null check (amount > 0),
  paid_to text,
  method text not null default 'cash' check (method in ('cash','upi','bank','other')),
  note text,
  session_id uuid references public.sessions(id) on delete set null,
  recurring_id uuid references public.recurring_expenses(id) on delete set null,
  month text,                            -- 'YYYY-MM' (permanent kharche ke duplicate rokne ke liye)
  created_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Ek permanent kharcha ek mahine me ek hi baar
create unique index if not exists idx_expenses_recurring_month
  on public.expenses(recurring_id, month)
  where recurring_id is not null and month is not null and deleted_at is null;

create index if not exists idx_income_date on public.income_entries(date) where deleted_at is null;
create index if not exists idx_expenses_date on public.expenses(date) where deleted_at is null;
create index if not exists idx_expenses_category on public.expenses(category, date) where deleted_at is null;

-- ---------- Row Level Security ----------
alter table public.sessions           enable row level security;
alter table public.income_entries     enable row level security;
alter table public.expenses           enable row level security;
alter table public.recurring_expenses enable row level security;

-- Session: Admin + Principal dekhen; naya session / band karna sirf Admin
drop policy if exists sessions_select on public.sessions;
drop policy if exists sessions_super_insert on public.sessions;
drop policy if exists sessions_super_update on public.sessions;
drop policy if exists sessions_super_delete on public.sessions;
create policy sessions_select on public.sessions for select to authenticated
  using (public.is_admin());
create policy sessions_super_insert on public.sessions for insert to authenticated
  with check (public.is_super_admin());
create policy sessions_super_update on public.sessions for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy sessions_super_delete on public.sessions for delete to authenticated
  using (public.is_super_admin());

-- Income: Admin + Principal dekhen/joden/sudharen; permanent delete sirf Admin
drop policy if exists income_select on public.income_entries;
drop policy if exists income_insert on public.income_entries;
drop policy if exists income_update on public.income_entries;
drop policy if exists income_super_delete on public.income_entries;
create policy income_select on public.income_entries for select to authenticated
  using (public.is_admin());
create policy income_insert on public.income_entries for insert to authenticated
  with check (public.is_admin());
create policy income_update on public.income_entries for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy income_super_delete on public.income_entries for delete to authenticated
  using (public.is_super_admin());

-- Expense: Admin + Principal, par salary wala kharcha sirf Admin ko dikhega/judega
drop policy if exists expenses_select on public.expenses;
drop policy if exists expenses_insert on public.expenses;
drop policy if exists expenses_update on public.expenses;
drop policy if exists expenses_super_delete on public.expenses;
create policy expenses_select on public.expenses for select to authenticated
  using (public.is_super_admin() or (public.is_admin() and category <> 'salary'));
create policy expenses_insert on public.expenses for insert to authenticated
  with check (public.is_super_admin() or (public.is_admin() and category <> 'salary'));
create policy expenses_update on public.expenses for update to authenticated
  using (public.is_super_admin() or (public.is_admin() and category <> 'salary'))
  with check (public.is_super_admin() or (public.is_admin() and category <> 'salary'));
create policy expenses_super_delete on public.expenses for delete to authenticated
  using (public.is_super_admin());

-- Permanent kharcha: wahi niyam — salary wala sirf Admin
drop policy if exists recurring_select on public.recurring_expenses;
drop policy if exists recurring_insert on public.recurring_expenses;
drop policy if exists recurring_update on public.recurring_expenses;
drop policy if exists recurring_super_delete on public.recurring_expenses;
create policy recurring_select on public.recurring_expenses for select to authenticated
  using (public.is_super_admin() or (public.is_admin() and category <> 'salary'));
create policy recurring_insert on public.recurring_expenses for insert to authenticated
  with check (public.is_super_admin() or (public.is_admin() and category <> 'salary'));
create policy recurring_update on public.recurring_expenses for update to authenticated
  using (public.is_super_admin() or (public.is_admin() and category <> 'salary'))
  with check (public.is_super_admin() or (public.is_admin() and category <> 'salary'));
create policy recurring_super_delete on public.recurring_expenses for delete to authenticated
  using (public.is_super_admin());

-- Teacher/Staff ke liye koi policy nahi = hisab bilkul nahi dikhega.
-- Anon (bina login) ke liye bhi kuch nahi.


-- ===== Batch-wise Attendance Rights (16 Dec 2026) =====
-- Poora migration schema_attendance_rights.sql me hai; fresh install ke liye wahi yahan bhi hai.
-- Tathagata PSC Academy — Batch-wise Attendance Rights (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, batches, attendance,
-- teacher_attendance, staff_attendance, is_admin = Admin+Principal,
-- is_super_admin = sirf Admin, is_staff, is_active_user).
--
-- Faisla (plan 12.9):
-- * Student attendance ek hi page se, saare batch section-wise.
-- * Jis teacher/staff ko jis batch ka right hai, bas wahi batch use
--   dikhega aur wahi ki attendance woh dekh/bhar sakega (UI + RLS dono).
-- * Ek teacher ko kai (multiple) batch ka right mil sakta hai.
-- * Admin ko sab batch; Principal ko bhi sab student batch.
-- * Teacher/staff ki apni attendance (teaching + non-teaching) sirf
--   Admin aur Principal lagayenge — koi apni haaziri nahi badal sakega.
-- * Right Admin deta hai: app me Zyaada -> User / Rights me teacher ke
--   neeche batch tick karke Save.

-- ---------- Kis profile ko kaun-sa batch ----------
create table if not exists public.profile_batches (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  batch_id   uuid not null references public.batches(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_id, batch_id)
);
create index if not exists idx_profile_batches_batch
  on public.profile_batches(batch_id);

-- Purane teacher-batch link (batch_teachers) se right seed kar do,
-- taaki jis teacher ko jo batch pehle se diya tha woh bana rahe.
insert into public.profile_batches (profile_id, batch_id)
select t.profile_id, bt.batch_id
from public.batch_teachers bt
join public.teachers t on t.id = bt.teacher_id
where t.profile_id is not null and t.deleted_at is null
on conflict (profile_id, batch_id) do nothing;

-- ---------- Helper: is batch ka right hai kya ----------
-- Admin + Principal (is_admin) ko sab batch apne aap.
create or replace function public.has_batch_right(p_batch_id uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.profile_batches pb
    join public.profiles pr on pr.id = pb.profile_id
    where pb.profile_id = auth.uid()
      and pb.batch_id = p_batch_id
      and pr.active);
$$;

-- my_batch_ids ab profile_batches se (purani policies bhi sahi rahen)
create or replace function public.my_batch_ids() returns setof uuid
language sql security definer stable set search_path = public as $$
  select pb.batch_id from public.profile_batches pb
  join public.profiles pr on pr.id = pb.profile_id
  where pb.profile_id = auth.uid() and pr.active;
$$;

-- ---------- profile_batches RLS ----------
alter table public.profile_batches enable row level security;
-- Apne right khud dekho; Admin sabke dekhe. Right dena/badlana sirf Admin.
drop policy if exists profile_batches_select on public.profile_batches;
drop policy if exists profile_batches_super_insert on public.profile_batches;
drop policy if exists profile_batches_super_update on public.profile_batches;
drop policy if exists profile_batches_super_delete on public.profile_batches;
create policy profile_batches_select on public.profile_batches for select to authenticated
  using (profile_id = auth.uid() or public.is_super_admin());
create policy profile_batches_super_insert on public.profile_batches for insert to authenticated
  with check (public.is_super_admin());
create policy profile_batches_super_update on public.profile_batches for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy profile_batches_super_delete on public.profile_batches for delete to authenticated
  using (public.is_super_admin());

-- ---------- Student attendance: sirf apne batch ki ----------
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
  using (public.has_batch_right(batch_id));
create policy attendance_insert on public.attendance for insert to authenticated
  with check (public.has_batch_right(batch_id));
create policy attendance_update on public.attendance for update to authenticated
  using (public.has_batch_right(batch_id))
  with check (public.has_batch_right(batch_id));
create policy attendance_super_delete on public.attendance for delete to authenticated
  using (public.is_super_admin());

-- ---------- Student list: teacher sirf apne batch ke ----------
-- Admin/Principal sab; Staff (clerk/librarian) sab (library ke liye);
-- Teacher sirf tick kiye hue batch ke student.
drop policy if exists students_teacher_select on public.students;
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or batch_id in (select public.my_batch_ids())));

-- ---------- Teacher attendance: sirf Admin + Principal ----------
drop policy if exists teacher_attendance_admin_all on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_update on public.teacher_attendance;
drop policy if exists teacher_attendance_select on public.teacher_attendance;
drop policy if exists teacher_attendance_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_update on public.teacher_attendance;
drop policy if exists teacher_attendance_principal_delete on public.teacher_attendance;
drop policy if exists teacher_attendance_super_delete on public.teacher_attendance;
create policy teacher_attendance_select on public.teacher_attendance for select to authenticated
  using (public.is_admin());
create policy teacher_attendance_insert on public.teacher_attendance for insert to authenticated
  with check (public.is_admin());
create policy teacher_attendance_update on public.teacher_attendance for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy teacher_attendance_super_delete on public.teacher_attendance for delete to authenticated
  using (public.is_super_admin());

-- ---------- Non-teaching staff attendance: sirf Admin + Principal ----------
drop policy if exists staff_attendance_admin_all on public.staff_attendance;
drop policy if exists staff_attendance_staff_insert on public.staff_attendance;
drop policy if exists staff_attendance_staff_update on public.staff_attendance;
drop policy if exists staff_attendance_select on public.staff_attendance;
drop policy if exists staff_attendance_insert on public.staff_attendance;
drop policy if exists staff_attendance_update on public.staff_attendance;
drop policy if exists staff_attendance_principal_delete on public.staff_attendance;
drop policy if exists staff_attendance_super_delete on public.staff_attendance;
create policy staff_attendance_select on public.staff_attendance for select to authenticated
  using (public.is_admin());
create policy staff_attendance_insert on public.staff_attendance for insert to authenticated
  with check (public.is_admin());
create policy staff_attendance_update on public.staff_attendance for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy staff_attendance_super_delete on public.staff_attendance for delete to authenticated
  using (public.is_super_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.


-- ---------- Fees pre-fill: batches.monthly_fee (16 Dec 2026) ----------
-- (schema_fees_prefill.sql — purane database par wahi file alag se chalao)
alter table public.batches
  add column if not exists monthly_fee numeric(10,2) not null default 0;
update public.batches
set monthly_fee = case
      when fee_cycle = 'yearly' then round(fee_amount / 12)
      else fee_amount
    end
where monthly_fee = 0 and fee_amount > 0;
comment on column public.batches.monthly_fee is
  'Batch ki mahine ki fees — fees jama karte samay pre-fill hoti hai';


-- ---------- eSkooly se aage: fee heads / previous balance / remark / bonus ----------
-- (schema_eskooly_gaps.sql — purane database par wahi file alag se chalao)
create table if not exists public.fee_heads (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid references public.batches(id) on delete cascade,
  head text not null check (head in
    ('Admission','Registration','Books','Notes','Test Series','Fine','Other')),
  amount numeric(10,2) not null default 0 check (amount >= 0),
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists idx_fee_heads_batch_head
  on public.fee_heads(coalesce(batch_id, '00000000-0000-0000-0000-000000000000'::uuid), head)
  where deleted_at is null;
insert into public.fee_heads (batch_id, head, amount)
select null, h, 0
from unnest(array['Admission','Registration','Books','Notes','Test Series','Fine','Other']) as h
where not exists (
  select 1 from public.fee_heads f
  where f.batch_id is null and f.head = h and f.deleted_at is null);
alter table public.fee_heads enable row level security;
drop policy if exists fee_heads_select on public.fee_heads;
drop policy if exists fee_heads_admin_insert on public.fee_heads;
drop policy if exists fee_heads_admin_update on public.fee_heads;
drop policy if exists fee_heads_super_delete on public.fee_heads;
create policy fee_heads_select on public.fee_heads for select to authenticated
  using (public.is_active_user());
create policy fee_heads_admin_insert on public.fee_heads for insert to authenticated
  with check (public.is_admin());
create policy fee_heads_admin_update on public.fee_heads for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy fee_heads_super_delete on public.fee_heads for delete to authenticated
  using (public.is_super_admin());
alter table public.fees_payments
  add column if not exists heads jsonb not null default '[]'::jsonb;
alter table public.fees_payments
  add column if not exists previous_balance numeric(10,2) not null default 0;
alter table public.attendance
  add column if not exists remark text;
alter table public.staff_payments
  add column if not exists bonus numeric(10,2) not null default 0;
alter table public.staff_payments
  add column if not exists deduction numeric(10,2) not null default 0;

-- ============================================================
-- Advance Fees + Active/Inactive + Pro Features (16 Dec 2026)
-- fresh install me ye bhi chalega. Purane project me sirf
-- schema_pro_features.sql chalana hai, poora schema.sql dobara nahi.
-- ============================================================
-- Tathagata PSC Academy — Advance Fees + Active/Inactive + Pro Features (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, batches, students, teachers,
-- staff, fees_payments, is_admin = Admin+Principal, is_super_admin = sirf
-- Admin, is_active_user).
--
-- Kya banta hai:
-- * Advance fees: fees_payments me advance_group/advance_months/
--   advance_discount — har mahine ki alag entry, ek group me judi hui.
-- * Alumni: students.left_reason + left_date.
-- * Admission enquiry, Leave, Payroll heads, Notice/Event, Visitor
--   register, Inventory/Stock (stock trigger se apne aap sahi).
-- Migration na chala ho to app tootta nahi — Pro cards par notice aayega,
-- advance fees entry phir bhi mahine-wise banegi (group column nahi lagega).

-- ---------- Advance fees ----------
alter table public.fees_payments add column if not exists advance_group uuid;
alter table public.fees_payments add column if not exists advance_months int;
alter table public.fees_payments
  add column if not exists advance_discount numeric(10,2) not null default 0;
create index if not exists idx_fees_advance_group
  on public.fees_payments(advance_group) where advance_group is not null;

-- ---------- Alumni ----------
alter table public.students add column if not exists left_reason text;
alter table public.students add column if not exists left_date date;

-- ---------- Admission Enquiry ----------
create table if not exists public.enquiries (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  mobile text,
  batch_id uuid references public.batches(id) on delete set null,
  follow_up_date date,
  status text not null default 'new'
    check (status in ('new','contacted','visit','admitted','not_interested')),
  note text,
  student_id uuid references public.students(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Leave ----------
create table if not exists public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid references public.teachers(id) on delete cascade,
  staff_id uuid references public.staff(id) on delete cascade,
  profile_id uuid references public.profiles(id) on delete set null,
  from_date date not null,
  to_date date not null check (to_date >= from_date),
  reason text,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  decided_by uuid references public.profiles(id) on delete set null,
  decided_at timestamptz,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (teacher_id is not null or staff_id is not null)
);

-- ---------- Payroll Heads (sirf Admin) ----------
create table if not exists public.payroll_heads (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type text not null check (type in ('allowance','deduction')),
  amount numeric(10,2) not null default 0 check (amount >= 0),
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Notice / Event ----------
create table if not exists public.notices (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text,
  event_date date,
  audience text not null default 'all'
    check (audience in ('all','students','teachers','staff')),
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Visitor Register ----------
create table if not exists public.visitors (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  mobile text,
  purpose text,
  person_to_meet text,
  visit_date date not null default current_date,
  in_time time,
  out_time time,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Inventory / Stock ----------
create table if not exists public.inventory_items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text,
  unit text,
  stock_qty numeric(10,2) not null default 0,
  low_stock numeric(10,2) not null default 0,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.inventory_moves (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.inventory_items(id) on delete cascade,
  type text not null check (type in ('in','out')),
  qty numeric(10,2) not null check (qty > 0),
  note text,
  move_date date not null default current_date,
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Stock In/Out par bacha stock apne aap sahi rakho (undo par ulta bhi)
create or replace function public.apply_stock_move() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' and new.deleted_at is null then
    update public.inventory_items
      set stock_qty = stock_qty + (case when new.type = 'in' then new.qty else -new.qty end),
          updated_at = now()
      where id = new.item_id;
  elsif tg_op = 'UPDATE' and old.deleted_at is null and new.deleted_at is not null then
    update public.inventory_items
      set stock_qty = stock_qty - (case when old.type = 'in' then old.qty else -old.qty end),
          updated_at = now()
      where id = old.item_id;
  elsif tg_op = 'UPDATE' and old.deleted_at is not null and new.deleted_at is null then
    update public.inventory_items
      set stock_qty = stock_qty + (case when new.type = 'in' then new.qty else -new.qty end),
          updated_at = now()
      where id = new.item_id;
  end if;
  return new;
end $$;
drop trigger if exists trg_stock_move on public.inventory_moves;
create trigger trg_stock_move after insert or update on public.inventory_moves
  for each row execute function public.apply_stock_move();

-- ---------- Row Level Security ----------
alter table public.enquiries       enable row level security;
alter table public.leave_requests  enable row level security;
alter table public.payroll_heads   enable row level security;
alter table public.notices         enable row level security;
alter table public.visitors        enable row level security;
alter table public.inventory_items enable row level security;
alter table public.inventory_moves enable row level security;

-- Enquiry / Visitor / Stock: Admin + Principal; delete sirf Admin
drop policy if exists enquiries_select on public.enquiries;
drop policy if exists enquiries_insert on public.enquiries;
drop policy if exists enquiries_update on public.enquiries;
drop policy if exists enquiries_super_delete on public.enquiries;
create policy enquiries_select on public.enquiries for select to authenticated
  using (public.is_admin());
create policy enquiries_insert on public.enquiries for insert to authenticated
  with check (public.is_admin());
create policy enquiries_update on public.enquiries for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy enquiries_super_delete on public.enquiries for delete to authenticated
  using (public.is_super_admin());

drop policy if exists visitors_select on public.visitors;
drop policy if exists visitors_insert on public.visitors;
drop policy if exists visitors_update on public.visitors;
drop policy if exists visitors_super_delete on public.visitors;
create policy visitors_select on public.visitors for select to authenticated
  using (public.is_admin());
create policy visitors_insert on public.visitors for insert to authenticated
  with check (public.is_admin());
create policy visitors_update on public.visitors for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy visitors_super_delete on public.visitors for delete to authenticated
  using (public.is_super_admin());

drop policy if exists inventory_items_select on public.inventory_items;
drop policy if exists inventory_items_insert on public.inventory_items;
drop policy if exists inventory_items_update on public.inventory_items;
drop policy if exists inventory_items_super_delete on public.inventory_items;
create policy inventory_items_select on public.inventory_items for select to authenticated
  using (public.is_admin());
create policy inventory_items_insert on public.inventory_items for insert to authenticated
  with check (public.is_admin());
create policy inventory_items_update on public.inventory_items for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy inventory_items_super_delete on public.inventory_items for delete to authenticated
  using (public.is_super_admin());

drop policy if exists inventory_moves_select on public.inventory_moves;
drop policy if exists inventory_moves_insert on public.inventory_moves;
drop policy if exists inventory_moves_update on public.inventory_moves;
drop policy if exists inventory_moves_super_delete on public.inventory_moves;
create policy inventory_moves_select on public.inventory_moves for select to authenticated
  using (public.is_admin());
create policy inventory_moves_insert on public.inventory_moves for insert to authenticated
  with check (public.is_admin());
create policy inventory_moves_update on public.inventory_moves for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy inventory_moves_super_delete on public.inventory_moves for delete to authenticated
  using (public.is_super_admin());

-- Payroll heads: salary ki tarah sirf Admin, Principal ko bhi nahi
drop policy if exists payroll_heads_all on public.payroll_heads;
create policy payroll_heads_all on public.payroll_heads for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

-- Notice: sab login wale dekhen; lagana/badlana Admin+Principal; delete Admin
drop policy if exists notices_select on public.notices;
drop policy if exists notices_insert on public.notices;
drop policy if exists notices_update on public.notices;
drop policy if exists notices_super_delete on public.notices;
create policy notices_select on public.notices for select to authenticated
  using (public.is_active_user());
create policy notices_insert on public.notices for insert to authenticated
  with check (public.is_admin());
create policy notices_update on public.notices for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy notices_super_delete on public.notices for delete to authenticated
  using (public.is_super_admin());

-- Leave: apni arzi khud dekho/maango; Admin+Principal sab dekhen aur
-- manzoor/na-manzoor karein; delete sirf Admin
drop policy if exists leave_select on public.leave_requests;
drop policy if exists leave_insert on public.leave_requests;
drop policy if exists leave_update on public.leave_requests;
drop policy if exists leave_super_delete on public.leave_requests;
create policy leave_select on public.leave_requests for select to authenticated
  using (public.is_admin() or profile_id = auth.uid());
create policy leave_insert on public.leave_requests for insert to authenticated
  with check (public.is_active_user()
    and (public.is_admin() or profile_id = auth.uid()));
create policy leave_update on public.leave_requests for update to authenticated
  using (public.is_admin() or (profile_id = auth.uid() and status = 'pending'))
  with check (public.is_admin() or (profile_id = auth.uid() and status = 'pending'));
create policy leave_super_delete on public.leave_requests for delete to authenticated
  using (public.is_super_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.


-- ============================================================
-- Teacher/Staff password khud banaye, entry Admin ki + Photo — 16 Dec 2026
-- Fresh install me ye bhi chalega. Purane project me sirf
-- schema_signup_photo.sql chalana hai, poora schema.sql dobara nahi.
-- ============================================================
-- Tathagata PSC Academy — Teacher/Staff password khud banaye, par entry
-- Admin ki + Photo (student/teacher/staff) — 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, students, teachers, staff,
-- is_admin = Admin+Principal, is_super_admin = sirf Admin, is_active_user).
--
-- Flow (Admin ke add karne ka hi matlab hai, password teacher ka apna):
-- 1. Admin pehle teacher/staff add karta hai email ke saath — wahi asal
--    entry hai, batch bhi Admin hi deta hai.
-- 2. Teacher login screen par USI email se account/password banata hai.
--    System email match karke use usi teacher record se jod deta hai,
--    profile Active ho jata hai aur Admin ke diye batch ke attendance
--    rights (profile_batches) apne aap mil jate hain.
-- 3. Jis email ko Admin ne add nahi kiya, uska account bane bhi to koi
--    access nahi — profile Pending (inactive) rehta hai, login par
--    "Admin ne aapko add nahi kiya hai" dikhta hai, aur User / Rights ki
--    pending list me dikhta hai. Admin chahe to use teacher/staff me add
--    karke jod de (tab login chalu), ya hata de (rejected).
-- * students/teachers/staff.photo_url — storage path rehta hai.
-- * Storage bucket 'photos' (private): login wale photo dekh sakte hain
--   (signed URL), upload/badlav sirf Admin+Principal.
-- Migration na chala ho to app tootta nahi — photo par saaf notice
-- aayega, par signup-jodne ke liye ye Run karna zaroori hai.

-- ---------- Profiles: email + approved + rejected ----------
alter table public.profiles add column if not exists email text;
alter table public.profiles
  add column if not exists approved boolean not null default true;
alter table public.profiles
  add column if not exists rejected boolean not null default false;

-- Purane profiles me email auth se bhar do
update public.profiles p
   set email = u.email
  from auth.users u
 where u.id = p.id and (p.email is null or p.email = '');

-- ---------- Email match karke jodna (asli kaam yahin hai) ----------
-- Diye hue auth user ko Admin ke add kiye teacher/staff record se email
-- match par jodo. Match mile to profile Active+approved, record par
-- profile_id, aur teacher ke batch rights profile_batches me.
-- Lautata hai: 'matched' | 'pending' | 'rejected'
create or replace function public.link_signup_profile(p_user uuid, p_email text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_teacher public.teachers%rowtype;
  v_staff   public.staff%rowtype;
  v_rejected boolean;
begin
  select rejected into v_rejected from public.profiles where id = p_user;
  if coalesce(v_rejected, false) then
    return 'rejected';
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
    -- Admin ke diye batch = attendance rights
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

  return 'pending';
end $$;

-- Login par app ye bulata hai: Admin ne baad me add kiya ho to bhi
-- email match hote hi jud jaye, dobara signup na karna pade.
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
  if v_role not in ('teacher', 'staff') then
    v_role := 'teacher';
  end if;
  v_result := public.link_signup_profile(auth.uid(), v_email);
  if v_result = 'pending' then
    -- Admin ne add nahi kiya: pending profile banao/taaza rakho,
    -- taaki User / Rights ki pending list me dikhe. Access kuch nahi.
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (auth.uid(), coalesce(v_name, v_email), v_email, v_role, false, false, false)
    on conflict (id) do update
      set email = excluded.email
      where public.profiles.approved = false
        and public.profiles.rejected = false;
  end if;
  return v_result;
end $$;

revoke all on function public.link_signup_profile(uuid, text) from public, anon, authenticated;
grant execute on function public.claim_signup() to authenticated;

-- ---------- Signup trigger: account bante hi match karke jodo ----------
create or replace function public.handle_new_signup() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_role text := coalesce(new.raw_user_meta_data ->> 'desired_role', 'teacher');
  v_name text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'name', '')), '');
begin
  if public.link_signup_profile(new.id, new.email) = 'pending' then
    if v_role not in ('teacher', 'staff') then
      v_role := 'teacher';
    end if;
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

-- Backup policy: trigger se profile na bana ho to login par user khud
-- sirf apna PENDING profile bana sake — role teacher/staff, active false,
-- approved false, rejected false. Apne ko Active/Admin karna mumkin nahi.
drop policy if exists profiles_self_signup_insert on public.profiles;
create policy profiles_self_signup_insert on public.profiles
  for insert to authenticated
  with check (id = auth.uid()
              and role in ('teacher', 'staff')
              and active = false
              and approved = false
              and rejected = false);

-- ---------- Photo column ----------
alter table public.students add column if not exists photo_url text;
alter table public.teachers add column if not exists photo_url text;
alter table public.staff    add column if not exists photo_url text;

-- ---------- Storage bucket 'photos' (private) ----------
-- Photo browser me 20-30KB tak compress hokar aati hai; bucket par bhi
-- 200KB ki seema aur sirf JPEG rakhi hai, taaki galti se badi file na jaye.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 204800, array['image/jpeg'])
on conflict (id) do update
  set public = false,
      file_size_limit = 204800,
      allowed_mime_types = array['image/jpeg'];

-- Login wale (active profile) photo dekh sakte hain — app signed URL
-- banata hai. Bina login (anon) kuch nahi dikhega.
drop policy if exists photos_select on storage.objects;
create policy photos_select on storage.objects
  for select to authenticated
  using (bucket_id = 'photos' and public.is_active_user());

-- Upload / badlav / hatana sirf Admin + Principal
drop policy if exists photos_insert on storage.objects;
create policy photos_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos' and public.is_admin());

drop policy if exists photos_update on storage.objects;
create policy photos_update on storage.objects
  for update to authenticated
  using (bucket_id = 'photos' and public.is_admin())
  with check (bucket_id = 'photos' and public.is_admin());

drop policy if exists photos_delete on storage.objects;
create policy photos_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'photos' and public.is_admin());

-- ===== Staff Plus: teacher/staff jaankari, practical salary, library rights (16 Dec 2026) =====
-- (schema_staff_plus.sql — purane database par wahi file alag se chalao)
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
-- Academy logo (key='academy_logo', schema_logo.sql): Admin ek baar
-- upload kare, path yahin save rahe, har active login wale ke document
-- me wahi logo lage. Baaki settings sirf Admin+Principal ko.
create policy app_settings_select on public.app_settings for select to authenticated
  using (public.is_admin()
         or (key = 'academy_logo' and public.is_active_user()));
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

-- ============================================================
-- Student Gap (schema_student_gap.sql) — 16 Dec 2026
-- ============================================================
-- Tathagata PSC Academy — Student Gap (beech me band, phir wapas)
-- 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, students,
-- is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_active_user, my_batch_ids).
--
-- Design (admission date kabhi nahi badlegi — woh asli rehti hai):
-- * Student beech me 21/45 din band raha, phir aa gaya, to beech ka
--   samay student_gaps me record hota hai. Admission date waisi ki
--   waisi, rejoin date gap ke to_date me.
-- * from_date = kis date se band (us din se fees/attendance nahi).
-- * to_date   = kis date se phir shuru (us din se fees/attendance).
--   to_date khali = abhi band hai. Gap din = to_date - from_date.
-- * fee_mode aadhe mahine ke liye hai (Admin wapas Active karte samay
--   chunta hai, default 'days'):
--     'days'   = din ke hisab se fees (jitne din aaya, utni fees)
--     'waived' = aadha mahina bhi poora maaf (us mahine fees 0)
--     'full'   = aadhe mahine ki bhi poori fees
--   Jis mahine poora band raha, us mahine fees hamesha 0 —
--   fee_mode kuch bhi ho. Defaulter list me gap mahina nahi aayega.
-- * Gap ke din attendance me absent nahi gine jayenge.
-- Migration na chala ho to app tootta nahi — Inactive/Active purane
-- tareeke se hoga aur notice aayega ki ye file Run karni baki hai.

create table if not exists public.student_gaps (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  from_date date not null,               -- kis date se band
  to_date date,                          -- kis date se phir shuru (khali = abhi band)
  reason text,                           -- band karne ki wajah
  fee_mode text not null default 'days'
    check (fee_mode in ('days','waived','full')),
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (to_date is null or to_date > from_date)
);
create index if not exists idx_student_gaps_student
  on public.student_gaps(student_id, from_date) where deleted_at is null;
-- Ek student ka ek samay par ek hi khula gap (abhi band wala)
create unique index if not exists idx_student_gaps_one_open
  on public.student_gaps(student_id)
  where to_date is null and deleted_at is null;

alter table public.student_gaps enable row level security;

-- Dekhna: Admin+Principal sab; teacher sirf apne batch ke student ka
-- gap (attendance/fees ka hisab sahi rakhne ke liye); staff sab student
-- dekh sakta hai isliye gap bhi. Bina login (anon) kuch nahi.
drop policy if exists student_gaps_select on public.student_gaps;
create policy student_gaps_select on public.student_gaps for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or exists (select 1 from public.students s
               where s.id = student_gaps.student_id
                 and s.batch_id in (select public.my_batch_ids()))));

-- Gap banana / band karna (rejoin) / fees ka tareeka badalna:
-- Admin + Principal (Active/Inactive screen bhi unhi ke paas hai)
drop policy if exists student_gaps_admin_insert on public.student_gaps;
drop policy if exists student_gaps_admin_update on public.student_gaps;
create policy student_gaps_admin_insert on public.student_gaps for insert to authenticated
  with check (public.is_admin());
create policy student_gaps_admin_update on public.student_gaps for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Permanent delete sirf Admin (galti wala gap hatana soft-delete se
-- hota hai, woh Admin+Principal update se kar sakte hain)
drop policy if exists student_gaps_super_delete on public.student_gaps;
create policy student_gaps_super_delete on public.student_gaps for delete to authenticated
  using (public.is_super_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ===== Student Batch Change (schema_batch_change.sql) =====
-- Tathagata PSC Academy — Student Batch Change (batch badalna)
-- 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, students, batches,
-- is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_active_user, is_staff, my_batch_ids).
--
-- Design (purana record purane batch me, naya naye batch me):
-- * Student ka batch badalte samay ek record student_batch_changes me
--   banta hai: kahan se kahan (from_batch_id -> to_batch_id), kis date
--   se (change_date — us date se attendance naye batch me lagegi, usse
--   pehle ki attendance purane batch me hi rahegi), aur naye batch ki
--   fees kis mahine se lagegi (fee_from_month, 'YYYY-MM' — Admin chunta
--   hai: usi mahine se ya agle mahine se).
-- * students.batch_id hamesha abhi wala (sabse naya) batch dikhata hai.
--   Purane mahine ki fees purane batch ke hisab se gini jayegi —
--   fee_from_month se pehle ke mahine purani fees, us mahine se nayi.
-- * from_batch_name / to_batch_name naam ki copy hai, taaki batch ka
--   naam badal jaye ya batch hat jaye to bhi history saaf dikhe.
-- * Student ki apni tay fees (students.fee_amount) ho to wohi lagegi,
--   batch badalne se fees nahi badlegi.
-- Migration na chala ho to app tootta nahi — Batch badlo purane tareeke
-- se sirf batch badal dega aur notice aayega ki ye file Run karni baki
-- hai; tab tak history aur fees ka mahina haath se dekhna hoga.

create table if not exists public.student_batch_changes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  from_batch_id uuid references public.batches(id) on delete set null,
  to_batch_id uuid references public.batches(id) on delete set null,
  from_batch_name text,                  -- naam ki copy (history ke liye)
  to_batch_name text,
  change_date date not null,             -- kis date se naya batch (attendance)
  fee_from_month text not null           -- naye batch ki fees kis mahine se
    check (fee_from_month ~ '^[0-9]{4}-[0-9]{2}$'),
  reason text,                           -- batch badalne ki wajah (chaho to)
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (from_batch_id is null or to_batch_id is null
         or from_batch_id <> to_batch_id)
);
create index if not exists idx_student_batch_changes_student
  on public.student_batch_changes(student_id, change_date)
  where deleted_at is null;

alter table public.student_batch_changes enable row level security;

-- Dekhna: Admin+Principal sab; teacher sirf apne batch ke student ka
-- batch-change (attendance/fees ka hisab sahi rakhne ke liye); staff
-- sab student dekh sakta hai isliye ye bhi. Bina login (anon) kuch nahi.
drop policy if exists student_batch_changes_select on public.student_batch_changes;
create policy student_batch_changes_select on public.student_batch_changes
  for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or exists (select 1 from public.students s
               where s.id = student_batch_changes.student_id
                 and s.batch_id in (select public.my_batch_ids()))));

-- Batch badalna / galti wala record hatana (soft-delete):
-- Admin + Principal (Batch badlo button bhi unhi ke paas hai)
drop policy if exists student_batch_changes_admin_insert on public.student_batch_changes;
drop policy if exists student_batch_changes_admin_update on public.student_batch_changes;
create policy student_batch_changes_admin_insert on public.student_batch_changes
  for insert to authenticated
  with check (public.is_admin());
create policy student_batch_changes_admin_update on public.student_batch_changes
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Permanent delete sirf Admin
drop policy if exists student_batch_changes_super_delete on public.student_batch_changes;
create policy student_batch_changes_super_delete on public.student_batch_changes
  for delete to authenticated
  using (public.is_super_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ============================================================
-- Test/Exam Marks + Batch Timetable (16 Dec 2026)
-- (schema_marks_report_timetable.sql — fresh install ke liye merge;
--  Fees Report maujooda fees/library data se banta hai)
-- ============================================================
-- Tathagata PSC Academy — Test/Exam Marks + Batch Timetable
-- (Fees Report maujooda fees/library data se banta hai, uske liye
--  koi nayi table nahi chahiye) — 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, batches, students,
-- teachers, profile_batches, is_admin = Admin+Principal,
-- is_super_admin = sirf Admin, is_active_user, my_batch_ids).
--
-- Kya banta hai:
-- * tests — test/exam: batch, date, title, subjects (jsonb:
--   [{"name":"Maths","max":50}, ...] — 1 ya zyada subject, har
--   subject ke MM alag).
-- * test_marks — student-wise marks (jsonb: {"Maths":45, ...}),
--   absent tick, total/percentage save hote hain, rank app ginata hai.
-- * timetable — batch ka din/sam ay/teacher/subject.
-- Rights: Admin+Principal sab batch; Teacher sirf apne batch
-- (profile_batches me tick kiye hue) ke test bana/marks bhar sakta
-- hai. Timetable sab login wale dekh sakte hain (teacher ko apni
-- class dikhegi), set karna Admin+Principal ka kaam hai.
-- Permanent delete sirf Admin. Bina login (anon) kuch nahi dikhega.
-- Migration na chala ho to app tootta nahi — Test/Timetable screen
-- par saaf notice aayega, baaki sab pehle jaisa chalega.

-- ---------- Helper: is batch ka kaam kar sakta hai kya ----------
-- Admin+Principal sab; Teacher sirf profile_batches me tick wala batch.
create or replace function public.can_manage_batch(p_batch uuid)
returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin()
      or (p_batch is not null and p_batch in (select public.my_batch_ids()));
$$;

-- ---------- Test / Exam ----------
create table if not exists public.tests (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.batches(id) on delete cascade,
  title text not null,
  test_date date not null default current_date,
  subjects jsonb not null default '[]'::jsonb,  -- [{"name":"Maths","max":50}]
  note text,
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_tests_batch_date
  on public.tests(batch_id, test_date desc) where deleted_at is null;

-- ---------- Student-wise marks ----------
create table if not exists public.test_marks (
  id uuid primary key default gen_random_uuid(),
  test_id uuid not null references public.tests(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  marks jsonb not null default '{}'::jsonb,     -- {"Maths":45,"English":38}
  absent boolean not null default false,
  total numeric(8,2) not null default 0,
  percentage numeric(6,2) not null default 0,
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (test_id, student_id)
);
create index if not exists idx_test_marks_student
  on public.test_marks(student_id) where deleted_at is null;
create index if not exists idx_test_marks_test
  on public.test_marks(test_id) where deleted_at is null;

-- ---------- Batch Timetable ----------
-- day_of_week: 0 = Ravivaar (Sunday) ... 6 = Shanivaar (Saturday),
-- JavaScript ke getDay() jaisa, taaki app me aaj ki class seedha mile.
create table if not exists public.timetable (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.batches(id) on delete cascade,
  day_of_week int not null check (day_of_week between 0 and 6),
  start_time time,
  end_time time,
  subject text,
  teacher_id uuid references public.teachers(id) on delete set null,
  note text,                                    -- room / khaas baat
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_time is null or start_time is null or end_time > start_time)
);
create index if not exists idx_timetable_day
  on public.timetable(day_of_week, start_time) where deleted_at is null;
create index if not exists idx_timetable_batch
  on public.timetable(batch_id) where deleted_at is null;

-- ---------- Row Level Security ----------
alter table public.tests      enable row level security;
alter table public.test_marks enable row level security;
alter table public.timetable  enable row level security;

-- Tests: Admin+Principal sab; Teacher sirf apne batch ke.
-- Banana/badlana (soft-delete bhi) wahi; permanent delete sirf Admin.
drop policy if exists tests_select on public.tests;
drop policy if exists tests_insert on public.tests;
drop policy if exists tests_update on public.tests;
drop policy if exists tests_super_delete on public.tests;
create policy tests_select on public.tests for select to authenticated
  using (public.is_active_user() and public.can_manage_batch(batch_id));
create policy tests_insert on public.tests for insert to authenticated
  with check (public.is_active_user() and public.can_manage_batch(batch_id));
create policy tests_update on public.tests for update to authenticated
  using (public.is_active_user() and public.can_manage_batch(batch_id))
  with check (public.is_active_user() and public.can_manage_batch(batch_id));
create policy tests_super_delete on public.tests for delete to authenticated
  using (public.is_super_admin());

-- Marks: test jis batch ka hai, usi ke right se dekho/bharo.
drop policy if exists test_marks_select on public.test_marks;
drop policy if exists test_marks_insert on public.test_marks;
drop policy if exists test_marks_update on public.test_marks;
drop policy if exists test_marks_super_delete on public.test_marks;
create policy test_marks_select on public.test_marks for select to authenticated
  using (public.is_active_user() and exists (
    select 1 from public.tests t
    where t.id = test_marks.test_id
      and public.can_manage_batch(t.batch_id)));
create policy test_marks_insert on public.test_marks for insert to authenticated
  with check (public.is_active_user() and exists (
    select 1 from public.tests t
    where t.id = test_marks.test_id and t.deleted_at is null
      and public.can_manage_batch(t.batch_id)));
create policy test_marks_update on public.test_marks for update to authenticated
  using (public.is_active_user() and exists (
    select 1 from public.tests t
    where t.id = test_marks.test_id
      and public.can_manage_batch(t.batch_id)))
  with check (public.is_active_user() and exists (
    select 1 from public.tests t
    where t.id = test_marks.test_id
      and public.can_manage_batch(t.batch_id)));
create policy test_marks_super_delete on public.test_marks for delete to authenticated
  using (public.is_super_admin());

-- Timetable: sab login wale dekhen (teacher ko apni class, dashboard
-- par aaj ki class); set karna/badlana Admin+Principal; permanent
-- delete sirf Admin.
drop policy if exists timetable_select on public.timetable;
drop policy if exists timetable_insert on public.timetable;
drop policy if exists timetable_update on public.timetable;
drop policy if exists timetable_super_delete on public.timetable;
create policy timetable_select on public.timetable for select to authenticated
  using (public.is_active_user());
create policy timetable_insert on public.timetable for insert to authenticated
  with check (public.is_admin());
create policy timetable_update on public.timetable for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy timetable_super_delete on public.timetable for delete to authenticated
  using (public.is_super_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ============================================================
-- Student/Parent Portal + Sibling/Family + Online UPI Payment
-- (schema_portal_family_payment.sql — fresh install me bhi yahi)
-- ============================================================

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

-- ============================================================
-- Admission Letter Terms (17 Dec 2026) — schema_admission_terms.sql
-- ============================================================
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

insert into public.app_settings (key, value) values ('admission_terms',
'Fees हर महीने की 7 तारीख़ तक जमा करनी होगी; उसके बाद ₹100 late fee लगेगा।
बीच महीने में admission हो या student बीच महीने में छोड़े, उस महीने की fees दिन के हिसाब से लगेगी — पूरे महीने की नहीं।
Student कुछ दिन न आए तो उन दिन की fees वापस नहीं होगी; लंबे समय के लिए बंद करना हो तो पहले academy में बताएँ, तभी band दिन की fees नहीं लगेगी।
Batch और class का समय academy तय करेगी; समय बदले तो पहले बता दिया जाएगा।
किताब, copy और अपना सामान student को साथ लाना होगा; academy का सामान खराब हो तो उसकी भरपाई करनी होगी।
Student का mobile number या पता बदले तो academy में तुरंत बताएँ, ताकि fees और ज़रूरी सूचना मिलती रहे।
Admission छोड़ना हो तो पहले academy में बताएँ और बाकी fees जमा करके जाएँ।')
on conflict (key) do nothing;

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.

-- ============================================================
-- SMS (SIM) + Parent slip link (schema_sms_parent_link.sql)
-- ============================================================
-- Tathagata PSC Academy — Parent slip link (bina login, token) +
-- SIM SMS queue (Android app se auto SMS) — 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (students, batches,
-- fees_payments, attendance, library_members, library_payments,
-- families, is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_employee, has_right, my_batch_ids).
--
-- Design:
-- * SMS me short standard message + Details link jata hai:
--   https://manage.tathagatapsc.in/?p=<token>
--   Link khulte hi bina login parent ko sirf apne bachche ki
--   fees slip / baki / attendance (library member ko library
--   fees slip / baki) dikhta hai. Token 128-bit random hai,
--   database me sirf uska SHA-256 hash save hota hai — token
--   kahin se leak ho jaye to bhi purana link Admin band
--   (revoke) kar sakta hai, aur har link ki expiry hoti hai
--   (default 180 din, app me badal sakte ho).
-- * sms_queue: admission / fees jama / partial / reminder /
--   library fees par website ek pending SMS bana deti hai.
--   Android app (Tathagata ke phone, SIM wala) khula ho to
--   wahi SMS SIM se apne aap chala jata hai aur queue me
--   sent mark ho jata hai. Website par ho to pending list
--   me one-tap SMS button dikhta hai, ya app khulte hi
--   pending SMS apne aap bhej diye jate hain.
-- Migration na chala ho to app tootta nahi — SMS hisse par
-- notice dikhega, baaki system chalta rahega.

-- ---------- Parent link (token sirf hash me save) ----------
create table if not exists public.parent_links (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique,
  student_id uuid references public.students(id) on delete cascade,
  library_member_id uuid references public.library_members(id) on delete cascade,
  family_id uuid references public.families(id) on delete cascade,
  label text,                            -- kis kaam ke liye bana (fees/reminder...)
  expires_at timestamptz not null default (now() + interval '180 days'),
  revoked_at timestamptz,
  view_count int not null default 0,
  last_viewed_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  check (student_id is not null or library_member_id is not null
         or family_id is not null)
);
create index if not exists idx_parent_links_student
  on public.parent_links(student_id) where student_id is not null;
create index if not exists idx_parent_links_member
  on public.parent_links(library_member_id) where library_member_id is not null;
create index if not exists idx_parent_links_family
  on public.parent_links(family_id) where family_id is not null;

-- ---------- SMS queue ----------
create table if not exists public.sms_queue (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder')),
  student_id uuid references public.students(id) on delete set null,
  library_member_id uuid references public.library_members(id) on delete set null,
  family_id uuid references public.families(id) on delete set null,
  parent_link_id uuid references public.parent_links(id) on delete set null,
  mobile text not null,
  message text not null,
  month text,                            -- 'YYYY-MM' jis mahine ka SMS hai
  dedupe_key text,                       -- ek hi SMS do baar na bane
  status text not null default 'pending'
    check (status in ('pending','sent','failed','cancelled')),
  sent_at timestamptz,
  sent_via text,                         -- 'app' (SIM) / 'manual' (one-tap)
  error text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_sms_queue_status
  on public.sms_queue(status, created_at);
-- Ek dedupe_key ka ek hi pending/sent SMS (cancelled/failed dobara ban sakta hai)
create unique index if not exists idx_sms_queue_dedupe
  on public.sms_queue(dedupe_key)
  where dedupe_key is not null and status in ('pending','sent');

-- ---------- Link banana: token sirf ek baar wapas milta hai ----------
-- Admin/Principal kisi ka bhi; teacher sirf apne batch ke student ka;
-- library manage wala library member ka.
create or replace function public.create_parent_link(
  p_student uuid default null,
  p_member uuid default null,
  p_family uuid default null,
  p_days int default 180,
  p_label text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_row public.parent_links;
begin
  if not public.is_employee() then
    raise exception 'Login zaroori hai';
  end if;
  if p_student is null and p_member is null and p_family is null then
    raise exception 'Student / member / family me se ek chuno';
  end if;
  if not public.is_admin() then
    if p_student is not null and not exists (
      select 1 from public.students s
      where s.id = p_student and s.batch_id in (select public.my_batch_ids())) then
      raise exception 'Is student ka link banane ka right nahi hai';
    end if;
    if p_member is not null and not public.has_right('library_manage') then
      raise exception 'Library member ka link banane ka right nahi hai';
    end if;
    if p_family is not null then
      raise exception 'Family link sirf Admin/Principal bana sakta hai';
    end if;
  end if;
  -- 128-bit random token (uuid ke 32 hex akshar)
  v_token := replace(gen_random_uuid()::text, '-', '');
  insert into public.parent_links
    (token_hash, student_id, library_member_id, family_id, label,
     expires_at, created_by)
  values
    (encode(sha256(convert_to(v_token, 'utf8')), 'hex'),
     p_student, p_member, p_family, p_label,
     now() + make_interval(days => greatest(coalesce(p_days, 180), 1)),
     auth.uid())
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'token', v_token,
    'expires_at', v_row.expires_at);
end $$;
revoke all on function public.create_parent_link(uuid, uuid, uuid, int, text) from public;
grant execute on function public.create_parent_link(uuid, uuid, uuid, int, text) to authenticated;

-- ---------- Bina login parent view: sirf token wala data ----------
create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 16 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  update public.parent_links
     set view_count = view_count + 1, last_viewed_at = now()
   where id = v_link.id;

  -- Student (ek, ya family ke sab bachche)
  select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) into v_students
  from (
    select jsonb_build_object(
      'id', s.id, 'name', s.name,
      'batch', (select b.name from public.batches b where b.id = s.batch_id),
      'class_name', s.class_name,
      'admission_no', s.admission_no,
      'admission_date', s.admission_date,
      'monthly_fee', greatest(coalesce(s.fee_amount,
          (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
          - coalesce(s.discount, 0), 0),
      'month', v_month,
      'month_due', coalesce(
          (select max(f.amount_due + f.late_fee) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null),
          greatest(coalesce(s.fee_amount,
            (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
            - coalesce(s.discount, 0), 0)),
      'month_paid', coalesce(
          (select sum(f.amount_paid) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', f.month, 'amount_due', f.amount_due,
              'amount_paid', f.amount_paid, 'late_fee', f.late_fee,
              'paid_on', f.paid_on, 'method', f.method,
              'receipt_no', f.receipt_no) order by f.paid_on desc, f.created_at desc)
          from (select * from public.fees_payments
                 where student_id = s.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb),
      'attendance', jsonb_build_object(
          'month', v_month,
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and to_char(a.date, 'YYYY-MM') = v_month),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and to_char(a.date, 'YYYY-MM') = v_month),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and to_char(a.date, 'YYYY-MM') = v_month)),
      'library', (
          select jsonb_build_object('name', m.name, 'seat_no', m.seat_no,
              'fee_amount', m.fee_amount, 'month', v_month,
              'month_paid', coalesce((select sum(p.amount)
                  from public.library_payments p
                  where p.member_id = m.id and p.month = v_month
                    and p.deleted_at is null), 0),
              'payments', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'month', p.month, 'amount', p.amount,
                      'paid_on', p.paid_on, 'method', p.method,
                      'receipt_no', p.receipt_no)
                    order by p.paid_on desc, p.created_at desc)
                  from (select * from public.library_payments
                         where member_id = m.id and deleted_at is null
                         order by paid_on desc, created_at desc limit 24) p),
                  '[]'::jsonb))
          from public.library_members m
          where m.student_id = s.id and m.deleted_at is null
          order by m.active desc, m.created_at desc limit 1)
    ) as x
    from public.students s
    where s.deleted_at is null
      and (s.id = v_link.student_id
           or (v_link.family_id is not null and s.family_id = v_link.family_id))
  ) t;

  -- Library member (bahar wala member, student nahi)
  if v_link.library_member_id is not null then
    select jsonb_build_object(
      'id', m.id, 'name', m.name, 'seat_no', m.seat_no,
      'fee_amount', m.fee_amount, 'start_date', m.start_date,
      'month', v_month,
      'month_paid', coalesce((select sum(p.amount)
          from public.library_payments p
          where p.member_id = m.id and p.month = v_month
            and p.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', p.month, 'amount', p.amount,
              'paid_on', p.paid_on, 'method', p.method,
              'receipt_no', p.receipt_no)
            order by p.paid_on desc, p.created_at desc)
          from (select * from public.library_payments
                 where member_id = m.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) p),
          '[]'::jsonb))
    into v_member
    from public.library_members m
    where m.id = v_link.library_member_id and m.deleted_at is null;
  end if;

  return jsonb_build_object('ok', true, 'month', v_month,
    'students', v_students, 'library_member', v_member,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.parent_view(text) from public;
grant execute on function public.parent_view(text) to anon, authenticated;

-- ---------- Row Level Security ----------
alter table public.parent_links enable row level security;
alter table public.sms_queue enable row level security;

-- Parent links: Admin/Principal sab dekhe/band kare; library manage
-- wala sirf library member ke link. Banana sirf RPC se hota hai.
drop policy if exists parent_links_select on public.parent_links;
drop policy if exists parent_links_update on public.parent_links;
drop policy if exists parent_links_super_delete on public.parent_links;
create policy parent_links_select on public.parent_links
  for select to authenticated
  using (public.is_admin()
         or (library_member_id is not null
             and public.has_right('library_manage')));
create policy parent_links_update on public.parent_links
  for update to authenticated
  using (public.is_admin()
         or (library_member_id is not null
             and public.has_right('library_manage')))
  with check (public.is_admin()
         or (library_member_id is not null
             and public.has_right('library_manage')));
create policy parent_links_super_delete on public.parent_links
  for delete to authenticated using (public.is_super_admin());

-- SMS queue: employee (Admin/Principal/Teacher/Staff) bana/dekh/
-- sent-mark kar sakta hai; student/parent portal ko kuch nahi.
-- Permanent delete sirf Admin.
drop policy if exists sms_queue_select on public.sms_queue;
drop policy if exists sms_queue_insert on public.sms_queue;
drop policy if exists sms_queue_update on public.sms_queue;
drop policy if exists sms_queue_super_delete on public.sms_queue;
create policy sms_queue_select on public.sms_queue
  for select to authenticated using (public.is_employee());
create policy sms_queue_insert on public.sms_queue
  for insert to authenticated with check (public.is_employee());
create policy sms_queue_update on public.sms_queue
  for update to authenticated
  using (public.is_employee()) with check (public.is_employee());
create policy sms_queue_super_delete on public.sms_queue
  for delete to authenticated using (public.is_super_admin());

-- Anon (bina login) ke liye table par koi policy nahi = kuch nahi
-- dikhega. Parent sirf parent_view(token) RPC se apna data dekhega.

-- ============================================================
-- Salary SMS + salary slip link (schema_salary_sms.sql)
-- ============================================================
-- Tathagata PSC Academy — Teacher/Staff Salary SMS + Salary Slip Link
-- 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (schema_sms_parent_link.sql:
-- parent_links + sms_queue; schema_staff_plus.sql: teacher_private,
-- employee_advances; staff_private, staff_payments, teachers, staff,
-- is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_employee, has_right).
--
-- Design:
-- * Salary/advance add hote hi teacher/staff ko SIM se auto SMS:
--   naam, mahina, salary rakam, baki ho to baki, Details link,
--   Regards: तथागत PSC Academy. Link parent-link wala hi system hai
--   (token hash, expiry, Admin band/revoke kar sakta hai), bas link
--   teacher/staff se juda hota hai aur khulte hi sirf usi ki salary
--   slip dikhti hai — bonus/deduction/absent katauti/advance
--   recovery/heads ke saath. Dusre ki salary kabhi nahi dikhegi.
-- * Salary private hai: salary link banana sirf Admin; salary SMS
--   queue aur salary link Principal/Teacher/Staff ko dikhenge hi
--   nahi (RLS). Parent/library SMS pehle jaise hi chalenge.
-- Migration na chala ho to app tootta nahi — salary save ho jayegi,
-- sirf salary SMS nahi jayega; fees/admission SMS chalte rahenge.

-- ---------- Parent link: teacher/staff + mahina ----------
alter table public.parent_links
  add column if not exists teacher_id uuid
    references public.teachers(id) on delete cascade;
alter table public.parent_links
  add column if not exists staff_id uuid
    references public.staff(id) on delete cascade;
alter table public.parent_links add column if not exists month text;
alter table public.parent_links drop constraint if exists parent_links_check;
alter table public.parent_links drop constraint if exists parent_links_subject_check;
alter table public.parent_links add constraint parent_links_subject_check
  check (student_id is not null or library_member_id is not null
         or family_id is not null or teacher_id is not null
         or staff_id is not null);
alter table public.parent_links drop constraint if exists parent_links_month_check;
alter table public.parent_links add constraint parent_links_month_check
  check (month is null or month ~ '^[0-9]{4}-[0-9]{2}$');
create index if not exists idx_parent_links_teacher
  on public.parent_links(teacher_id) where teacher_id is not null;
create index if not exists idx_parent_links_staff
  on public.parent_links(staff_id) where staff_id is not null;

-- ---------- SMS queue: teacher/staff + salary kind ----------
alter table public.sms_queue
  add column if not exists teacher_id uuid
    references public.teachers(id) on delete set null;
alter table public.sms_queue
  add column if not exists staff_id uuid
    references public.staff(id) on delete set null;
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check
  check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder',
     'salary_paid','salary_partial','advance_paid'));

-- ---------- Salary link banana: sirf Admin ----------
create or replace function public.create_salary_link(
  p_teacher uuid default null,
  p_staff uuid default null,
  p_days int default 180,
  p_label text default null,
  p_month text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_row public.parent_links;
begin
  if not public.is_super_admin() then
    raise exception 'Salary link sirf Admin bana sakta hai';
  end if;
  if (p_teacher is null) = (p_staff is null) then
    raise exception 'Teacher ya staff me se ek chuno';
  end if;
  v_token := replace(gen_random_uuid()::text, '-', '');
  insert into public.parent_links
    (token_hash, teacher_id, staff_id, label, month,
     expires_at, created_by)
  values
    (encode(sha256(convert_to(v_token, 'utf8')), 'hex'),
     p_teacher, p_staff, p_label, p_month,
     now() + make_interval(days => greatest(coalesce(p_days, 180), 1)),
     auth.uid())
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'token', v_token,
    'expires_at', v_row.expires_at);
end $$;
revoke all on function public.create_salary_link(uuid, uuid, int, text, text) from public;
grant execute on function public.create_salary_link(uuid, uuid, int, text, text) to authenticated;

-- ---------- Bina login salary slip: sirf token wale teacher/staff ki ----------
-- view_count parent_view() badhata hai (app dono bulata hai), isliye
-- yahan dobara nahi badhaya.
create or replace function public.employee_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_emp jsonb := null;
  v_month text;
  v_salary numeric := 0;
begin
  if p_token is null or length(p_token) < 16 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found or (v_link.teacher_id is null and v_link.staff_id is null) then
    return jsonb_build_object('ok', false, 'error', 'Salary link nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  v_month := coalesce(v_link.month,
    to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM'));
  v_salary := case when v_link.teacher_id is not null
    then coalesce((select monthly_salary from public.teacher_private
                    where teacher_id = v_link.teacher_id), 0)
    else coalesce((select monthly_salary from public.staff_private
                    where staff_id = v_link.staff_id), 0) end;

  select jsonb_build_object(
    'kind', case when v_link.teacher_id is not null then 'teacher' else 'staff' end,
    'name', coalesce(
      (select name from public.teachers where id = v_link.teacher_id),
      (select name from public.staff where id = v_link.staff_id)),
    'label', case when v_link.teacher_id is not null then 'Teaching Staff'
      else 'Non-Teaching Staff' || coalesce(
        ' · ' || nullif((select post from public.staff
                          where id = v_link.staff_id), ''), '') end,
    'monthly_salary', v_salary,
    'month', v_month,
    'month_paid', coalesce((select sum(amount) from public.staff_payments
        where type = 'salary' and month = v_month and deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0),
    'month_baki', greatest(v_salary + coalesce((
        select sum(coalesce(bonus,0) - coalesce(deduction,0)
                   - coalesce(absent_deduction,0)
                   - coalesce(advance_recovery,0) - amount)
        from public.staff_payments
        where type = 'salary' and month = v_month and deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0), 0),
    'advance_balance', greatest(coalesce((
        select sum(amount) from public.employee_advances
        where deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0)
      - coalesce((
        select sum(p.advance_recovery) from public.staff_payments p
        join public.employee_advances a on a.id = p.advance_id
        where p.type = 'salary' and p.deleted_at is null
          and ((v_link.teacher_id is not null and a.teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and a.staff_id = v_link.staff_id))), 0), 0),
    'payments', coalesce((
        select jsonb_agg(jsonb_build_object(
            'month', f.month, 'type', f.type, 'amount', f.amount,
            'base_amount', f.base_amount, 'bonus', f.bonus,
            'deduction', f.deduction,
            'absent_deduction', f.absent_deduction,
            'advance_recovery', f.advance_recovery, 'heads', f.heads,
            'paid_on', f.paid_on, 'method', f.method,
            'receipt_no', f.receipt_no, 'note', f.note)
          order by f.paid_on desc, f.created_at desc)
        from (select * from public.staff_payments
               where deleted_at is null
                 and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
                   or (v_link.staff_id is not null and staff_id = v_link.staff_id))
               order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb)
  ) into v_emp;

  return jsonb_build_object('ok', true, 'employee', v_emp,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.employee_view(text) from public;
grant execute on function public.employee_view(text) to anon, authenticated;

-- ---------- RLS: salary link/SMS sirf Admin ko ----------
-- Parent/library link pehle jaise: Admin+Principal sab (salary wale
-- chhodkar), library manage wala sirf library member ke.
drop policy if exists parent_links_select on public.parent_links;
drop policy if exists parent_links_update on public.parent_links;
create policy parent_links_select on public.parent_links
  for select to authenticated
  using (public.is_super_admin()
         or (public.is_admin() and teacher_id is null and staff_id is null)
         or (library_member_id is not null
             and public.has_right('library_manage')));
create policy parent_links_update on public.parent_links
  for update to authenticated
  using (public.is_super_admin()
         or (public.is_admin() and teacher_id is null and staff_id is null)
         or (library_member_id is not null
             and public.has_right('library_manage')))
  with check (public.is_super_admin()
         or (public.is_admin() and teacher_id is null and staff_id is null)
         or (library_member_id is not null
             and public.has_right('library_manage')));

-- SMS queue: salary/advance SMS (message me salary rakam hai) sirf
-- Admin bana/dekh/sent-mark karega; baaki SMS pehle jaise employee.
drop policy if exists sms_queue_select on public.sms_queue;
drop policy if exists sms_queue_insert on public.sms_queue;
drop policy if exists sms_queue_update on public.sms_queue;
create policy sms_queue_select on public.sms_queue
  for select to authenticated
  using (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')));
create policy sms_queue_insert on public.sms_queue
  for insert to authenticated
  with check (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')));
create policy sms_queue_update on public.sms_queue
  for update to authenticated
  using (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')))
  with check (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')));
-- Permanent delete pehle se sirf Admin hai (sms_queue_super_delete,
-- parent_links_super_delete) — waisa hi rakha hai.
-- Fix: tests <-> test_marks RLS infinite recursion (17 Dec 2026)
-- Portal migration me tests_select policy test_marks ko aur
-- test_marks_select policy tests ko refer karti thi — dono query
-- par "infinite recursion detected in policy" error aata tha,
-- isliye app Test band samajh raha tha jabki table maujood the.
-- Security-definer helper se recursion tootta hai.
create or replace function public.test_batch_of(p_test uuid)
returns uuid language sql security definer stable set search_path = public as $$
  select batch_id from public.tests where id = p_test;
$$;
create or replace function public.my_mark_in_test(p_test uuid)
returns boolean language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.test_marks m
                 where m.test_id = p_test
                   and m.student_id in (select public.my_student_ids()));
$$;
drop policy if exists tests_select on public.tests;
create policy tests_select on public.tests for select to authenticated
  using (public.is_active_user() and (
    public.can_manage_batch(batch_id) or public.my_mark_in_test(id)));
drop policy if exists test_marks_select on public.test_marks;
create policy test_marks_select on public.test_marks for select to authenticated
  using (public.is_active_user() and (
    student_id in (select public.my_student_ids())
    or public.can_manage_batch(public.test_batch_of(test_id))));
drop policy if exists test_marks_insert on public.test_marks;
create policy test_marks_insert on public.test_marks for insert to authenticated
  with check (public.is_active_user()
              and public.can_manage_batch(public.test_batch_of(test_id)));
drop policy if exists test_marks_update on public.test_marks;
create policy test_marks_update on public.test_marks for update to authenticated
  using (public.is_active_user()
         and public.can_manage_batch(public.test_batch_of(test_id)))
  with check (public.is_active_user()
              and public.can_manage_batch(public.test_batch_of(test_id)));
-- Tathagata PSC Academy — Janmdin shubhkamna SMS — 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle schema_sms_parent_link.sql aur schema_salary_sms.sql chale
-- hone chahiye. Isse sms_queue me 'birthday' kind jud jayega:
-- student/teacher/staff ke janmdin par subah auto SMS SIM se
-- jayega (dedupe_key se ek din me dobara nahi).
-- Migration na chala ho to app tootta nahi — janmdin SMS nahi
-- banega, baaki SMS chalte rahenge.

alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check
  check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder',
     'salary_paid','salary_partial','advance_paid',
     'birthday'));
-- Tathagata PSC Academy — Lagatar 5 din gairhazir SMS — 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle schema_sms_parent_link.sql, schema_salary_sms.sql aur
-- schema_birthday_sms.sql chale hone chahiye. Isse sms_queue me
-- 'absent_alert' kind jud jayega: student lagatar 5 din absent ho
-- to dashboard/attendance save par prompt aayega, ek tap me parent
-- ko SMS SIM se jayega (dedupe_key se usi silsile me dobara nahi).
-- Migration na chala ho to app tootta nahi — gairhaziri SMS nahi
-- banega, baaki SMS chalte rahenge.

alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check
  check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder',
     'salary_paid','salary_partial','advance_paid',
     'birthday','absent_alert'));

-- ---------- Batch Subjects (schema_batch_subjects.sql, 17 Dec 2026) ----------
alter table public.batches
  add column if not exists subjects jsonb not null default '[]'::jsonb;

-- ---------- Exam Sheet + SMS kinds + own salary (schema_exam_sheet.sql, 17 Dec 2026) ----------
-- ============================================================
-- Pariksha tithi-patrak + chhutti/fees/pustak smaran SMS prakar
-- + teacher/staff apna vetan dekh sake (dusre ka nahi)
-- 17 Dec 2026. Supabase SQL Editor me ek baar chalaiye.
-- Dobara chalane par bhi surakshit hai.
-- ============================================================

-- ---------- Pariksha tithi-patrak ----------
create table if not exists public.exam_sheets (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.batches(id) on delete cascade,
  title text not null,
  rows jsonb not null default '[]'::jsonb,   -- [{subject,date,start_time,end_time}]
  note text,
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_exam_sheets_batch
  on public.exam_sheets(batch_id) where deleted_at is null;
alter table public.exam_sheets enable row level security;

drop policy if exists exam_sheets_select on public.exam_sheets;
create policy exam_sheets_select on public.exam_sheets for select to authenticated
  using (public.is_admin() or public.can_manage_batch(batch_id)
         or batch_id in (select s.batch_id from public.students s
                         where s.id in (select public.my_student_ids())));
drop policy if exists exam_sheets_insert on public.exam_sheets;
create policy exam_sheets_insert on public.exam_sheets for insert to authenticated
  with check (public.is_admin() or public.can_manage_batch(batch_id));
drop policy if exists exam_sheets_update on public.exam_sheets;
create policy exam_sheets_update on public.exam_sheets for update to authenticated
  using (public.is_admin() or public.can_manage_batch(batch_id))
  with check (public.is_admin() or public.can_manage_batch(batch_id));
drop policy if exists exam_sheets_super_delete on public.exam_sheets;
create policy exam_sheets_super_delete on public.exam_sheets for delete to authenticated
  using (public.is_super_admin());

-- ---------- SMS ke naye prakar ----------
-- exam_sheet = pariksha tithi-patrak, holiday = chhutti suchna,
-- book_return = pustak vapsi smaran. Purane sab prakar waise hi rahenge.
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return'));

-- ---------- Teacher/staff: sirf apna vetan ----------
-- Apne record (profile_id = apna login) ka vetan, agrim aur
-- niji jaankari dekh sakte hain; dusre ka kuch nahi dikhega.
-- Likhna-badalna pehle ki tarah sirf Admin ka rahega.
drop policy if exists staff_payments_own_select on public.staff_payments;
create policy staff_payments_own_select on public.staff_payments
  for select to authenticated
  using (teacher_id in (select id from public.teachers where profile_id = auth.uid())
      or staff_id   in (select id from public.staff    where profile_id = auth.uid()));

drop policy if exists employee_advances_own_select on public.employee_advances;
create policy employee_advances_own_select on public.employee_advances
  for select to authenticated
  using (teacher_id in (select id from public.teachers where profile_id = auth.uid())
      or staff_id   in (select id from public.staff    where profile_id = auth.uid()));

drop policy if exists teacher_private_own_select on public.teacher_private;
create policy teacher_private_own_select on public.teacher_private
  for select to authenticated
  using (teacher_id in (select id from public.teachers where profile_id = auth.uid()));

drop policy if exists staff_private_own_select on public.staff_private;
create policy staff_private_own_select on public.staff_private
  for select to authenticated
  using (staff_id in (select id from public.staff where profile_id = auth.uid()));

-- Samay-saarini pehle se sab login walo ko dikhti hai; app me teacher ko
-- sirf apni class dikhai deti hai.

-- ============================================================
-- Chhota SMS: ek SMS ek hi gine (17 Dec 2026, Tathagata)
-- Link ka token 32 akshar se 10 akshar (base62, ~59-bit random),
-- isliye SMS me link chhota aata hai: manage.tathagatapsc.in/?<token>
-- Purane lambe token wale link bhi chalte rahenge (hash wahi hai,
-- sirf naye token chhote bante hain). Parent view me ab batch ka
-- pariksha tithi-patrak bhi dikhega, taaki SMS me sirf suchna aur
-- link jaye, tariqein link par dikhen.
-- Supabase SQL Editor me ek baar chalaiye. Dobara chalane par bhi
-- surakshit hai. Ye na chale to SMS lambe token ke saath jayega
-- (2 SMS gin sakta hai), baaki sab chalta rahega.
-- ============================================================

-- ---------- 10 akshar ka random token (base62) ----------
create or replace function public.sms_short_token()
returns text
language plpgsql volatile set search_path = public as $$
declare
  v_alphabet constant text :=
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  v_out text := '';
  v_bytes bytea;
  i int;
  b int;
begin
  while length(v_out) < 10 loop
    v_bytes := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    for i in 0..15 loop
      b := get_byte(v_bytes, i);
      if b < 248 then   -- 248 = 62*4, isliye har akshar barabar sambhav
        v_out := v_out || substr(v_alphabet, (b % 62) + 1, 1);
        exit when length(v_out) >= 10;
      end if;
    end loop;
  end loop;
  return v_out;
end $$;
revoke all on function public.sms_short_token() from public;

-- ---------- Link banana: ab chhota token ----------
create or replace function public.create_parent_link(
  p_student uuid default null,
  p_member uuid default null,
  p_family uuid default null,
  p_days int default 180,
  p_label text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_row public.parent_links;
begin
  if not public.is_employee() then
    raise exception 'Login zaroori hai';
  end if;
  if p_student is null and p_member is null and p_family is null then
    raise exception 'Student / member / family me se ek chuno';
  end if;
  if not public.is_admin() then
    if p_student is not null and not exists (
      select 1 from public.students s
      where s.id = p_student and s.batch_id in (select public.my_batch_ids())) then
      raise exception 'Is student ka link banane ka right nahi hai';
    end if;
    if p_member is not null and not public.has_right('library_manage') then
      raise exception 'Library member ka link banane ka right nahi hai';
    end if;
    if p_family is not null then
      raise exception 'Family link sirf Admin/Principal bana sakta hai';
    end if;
  end if;
  -- 128-bit random token (uuid ke 32 hex akshar)
  v_token := public.sms_short_token();
  insert into public.parent_links
    (token_hash, student_id, library_member_id, family_id, label,
     expires_at, created_by)
  values
    (encode(sha256(convert_to(v_token, 'utf8')), 'hex'),
     p_student, p_member, p_family, p_label,
     now() + make_interval(days => greatest(coalesce(p_days, 180), 1)),
     auth.uid())
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'token', v_token,
    'expires_at', v_row.expires_at);
end $$;
revoke all on function public.create_parent_link(uuid, uuid, uuid, int, text) from public;
grant execute on function public.create_parent_link(uuid, uuid, uuid, int, text) to authenticated;

create or replace function public.create_salary_link(
  p_teacher uuid default null,
  p_staff uuid default null,
  p_days int default 180,
  p_label text default null,
  p_month text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_row public.parent_links;
begin
  if not public.is_super_admin() then
    raise exception 'Salary link sirf Admin bana sakta hai';
  end if;
  if (p_teacher is null) = (p_staff is null) then
    raise exception 'Teacher ya staff me se ek chuno';
  end if;
  v_token := public.sms_short_token();
  insert into public.parent_links
    (token_hash, teacher_id, staff_id, label, month,
     expires_at, created_by)
  values
    (encode(sha256(convert_to(v_token, 'utf8')), 'hex'),
     p_teacher, p_staff, p_label, p_month,
     now() + make_interval(days => greatest(coalesce(p_days, 180), 1)),
     auth.uid())
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'token', v_token,
    'expires_at', v_row.expires_at);
end $$;
revoke all on function public.create_salary_link(uuid, uuid, int, text, text) from public;
grant execute on function public.create_salary_link(uuid, uuid, int, text, text) to authenticated;

-- ---------- Parent view: chhota token + tithi-patrak ----------
create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 8 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  update public.parent_links
     set view_count = view_count + 1, last_viewed_at = now()
   where id = v_link.id;

  -- Student (ek, ya family ke sab bachche)
  select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) into v_students
  from (
    select jsonb_build_object(
      'id', s.id, 'name', s.name,
      'batch', (select b.name from public.batches b where b.id = s.batch_id),
      'class_name', s.class_name,
      'admission_no', s.admission_no,
      'admission_date', s.admission_date,
      'monthly_fee', greatest(coalesce(s.fee_amount,
          (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
          - coalesce(s.discount, 0), 0),
      'month', v_month,
      'month_due', coalesce(
          (select max(f.amount_due + f.late_fee) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null),
          greatest(coalesce(s.fee_amount,
            (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
            - coalesce(s.discount, 0), 0)),
      'month_paid', coalesce(
          (select sum(f.amount_paid) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', f.month, 'amount_due', f.amount_due,
              'amount_paid', f.amount_paid, 'late_fee', f.late_fee,
              'paid_on', f.paid_on, 'method', f.method,
              'receipt_no', f.receipt_no) order by f.paid_on desc, f.created_at desc)
          from (select * from public.fees_payments
                 where student_id = s.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb),
      'exam_sheets', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', e.title, 'rows', e.rows, 'note', e.note)
            order by e.created_at desc)
          from (select * from public.exam_sheets
                 where batch_id = s.batch_id and deleted_at is null
                 order by created_at desc limit 3) e), '[]'::jsonb),
      'attendance', jsonb_build_object(
          'month', v_month,
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and to_char(a.date, 'YYYY-MM') = v_month),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and to_char(a.date, 'YYYY-MM') = v_month),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and to_char(a.date, 'YYYY-MM') = v_month)),
      'library', (
          select jsonb_build_object('name', m.name, 'seat_no', m.seat_no,
              'fee_amount', m.fee_amount, 'month', v_month,
              'month_paid', coalesce((select sum(p.amount)
                  from public.library_payments p
                  where p.member_id = m.id and p.month = v_month
                    and p.deleted_at is null), 0),
              'payments', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'month', p.month, 'amount', p.amount,
                      'paid_on', p.paid_on, 'method', p.method,
                      'receipt_no', p.receipt_no)
                    order by p.paid_on desc, p.created_at desc)
                  from (select * from public.library_payments
                         where member_id = m.id and deleted_at is null
                         order by paid_on desc, created_at desc limit 24) p),
                  '[]'::jsonb))
          from public.library_members m
          where m.student_id = s.id and m.deleted_at is null
          order by m.active desc, m.created_at desc limit 1)
    ) as x
    from public.students s
    where s.deleted_at is null
      and (s.id = v_link.student_id
           or (v_link.family_id is not null and s.family_id = v_link.family_id))
  ) t;

  -- Library member (bahar wala member, student nahi)
  if v_link.library_member_id is not null then
    select jsonb_build_object(
      'id', m.id, 'name', m.name, 'seat_no', m.seat_no,
      'fee_amount', m.fee_amount, 'start_date', m.start_date,
      'month', v_month,
      'month_paid', coalesce((select sum(p.amount)
          from public.library_payments p
          where p.member_id = m.id and p.month = v_month
            and p.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', p.month, 'amount', p.amount,
              'paid_on', p.paid_on, 'method', p.method,
              'receipt_no', p.receipt_no)
            order by p.paid_on desc, p.created_at desc)
          from (select * from public.library_payments
                 where member_id = m.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) p),
          '[]'::jsonb))
    into v_member
    from public.library_members m
    where m.id = v_link.library_member_id and m.deleted_at is null;
  end if;

  return jsonb_build_object('ok', true, 'month', v_month,
    'students', v_students, 'library_member', v_member,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.parent_view(text) from public;
grant execute on function public.parent_view(text) to anon, authenticated;

-- ---------- Salary view: chhota token ----------
create or replace function public.employee_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_emp jsonb := null;
  v_month text;
  v_salary numeric := 0;
begin
  if p_token is null or length(p_token) < 8 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found or (v_link.teacher_id is null and v_link.staff_id is null) then
    return jsonb_build_object('ok', false, 'error', 'Salary link nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  v_month := coalesce(v_link.month,
    to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM'));
  v_salary := case when v_link.teacher_id is not null
    then coalesce((select monthly_salary from public.teacher_private
                    where teacher_id = v_link.teacher_id), 0)
    else coalesce((select monthly_salary from public.staff_private
                    where staff_id = v_link.staff_id), 0) end;

  select jsonb_build_object(
    'kind', case when v_link.teacher_id is not null then 'teacher' else 'staff' end,
    'name', coalesce(
      (select name from public.teachers where id = v_link.teacher_id),
      (select name from public.staff where id = v_link.staff_id)),
    'label', case when v_link.teacher_id is not null then 'Teaching Staff'
      else 'Non-Teaching Staff' || coalesce(
        ' · ' || nullif((select post from public.staff
                          where id = v_link.staff_id), ''), '') end,
    'monthly_salary', v_salary,
    'month', v_month,
    'month_paid', coalesce((select sum(amount) from public.staff_payments
        where type = 'salary' and month = v_month and deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0),
    'month_baki', greatest(v_salary + coalesce((
        select sum(coalesce(bonus,0) - coalesce(deduction,0)
                   - coalesce(absent_deduction,0)
                   - coalesce(advance_recovery,0) - amount)
        from public.staff_payments
        where type = 'salary' and month = v_month and deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0), 0),
    'advance_balance', greatest(coalesce((
        select sum(amount) from public.employee_advances
        where deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0)
      - coalesce((
        select sum(p.advance_recovery) from public.staff_payments p
        join public.employee_advances a on a.id = p.advance_id
        where p.type = 'salary' and p.deleted_at is null
          and ((v_link.teacher_id is not null and a.teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and a.staff_id = v_link.staff_id))), 0), 0),
    'payments', coalesce((
        select jsonb_agg(jsonb_build_object(
            'month', f.month, 'type', f.type, 'amount', f.amount,
            'base_amount', f.base_amount, 'bonus', f.bonus,
            'deduction', f.deduction,
            'absent_deduction', f.absent_deduction,
            'advance_recovery', f.advance_recovery, 'heads', f.heads,
            'paid_on', f.paid_on, 'method', f.method,
            'receipt_no', f.receipt_no, 'note', f.note)
          order by f.paid_on desc, f.created_at desc)
        from (select * from public.staff_payments
               where deleted_at is null
                 and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
                   or (v_link.staff_id is not null and staff_id = v_link.staff_id))
               order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb)
  ) into v_emp;

  return jsonb_build_object('ok', true, 'employee', v_emp,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.employee_view(text) from public;
grant execute on function public.employee_view(text) to anon, authenticated;
-- Tathagata PSC Academy — Praman-patra / Pravesh-patra (17 Dec 2026)
-- Sirf SMS ka naya prakar 'admit_card' jodta hai. Praman-patra aur
-- pravesh-patra maujooda data se bante hain, nayi table nahi chahiye.
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card'));

-- ---------- Fees kisht + Library jurmana + Dastavej (schema_installment_fine_documents.sql, 17 Dec 2026) ----------
-- Tathagata PSC Academy — Fees kisht + Library jurmana + Dastavej
-- (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema (profiles/students/library/sms_queue/storage photos
-- wale hisse, khaas taur par has_right) chale hone chahiye.
-- Migration na chala ho to app tootta nahi: kisht/dastavej screen par
-- "abhi chalu nahi hai" aayega, kitab wapsi bina jurmana दर्ज hue hogi.

-- ---------- 1. Fees ki kisht ----------
-- Kab kitna lena hai. Jama normal fees_payments se hota hai, yahan
-- sirf paid_amount/receipt judta hai — hisab dohra nahi hota.
create table if not exists public.fee_installments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  amount numeric(10,2) not null check (amount > 0),
  due_date date not null,
  note text,
  paid_amount numeric(10,2) not null default 0 check (paid_amount >= 0),
  paid_on date,
  receipt_no text,
  status text not null default 'pending' check (status in ('pending','waived')),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_fee_installments_due
  on public.fee_installments(due_date) where deleted_at is null;
create index if not exists idx_fee_installments_student
  on public.fee_installments(student_id) where deleted_at is null;
alter table public.fee_installments enable row level security;
drop policy if exists fee_installments_admin_all on public.fee_installments;
create policy fee_installments_admin_all on public.fee_installments
  for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ---------- 2. Library jurmana ----------
-- Dar Admin library setting se badalta hai; 0 = jurmana band.
-- Default 5 rupaye prati din, chhoot ke din 0.
alter table public.library_settings
  add column if not exists fine_per_day numeric(10,2) not null default 5;
alter table public.library_settings
  add column if not exists fine_grace_days int not null default 0
  check (fine_grace_days >= 0);
alter table public.book_issues
  add column if not exists fine_amount numeric(10,2) not null default 0;
alter table public.book_issues
  add column if not exists fine_paid numeric(10,2) not null default 0;
alter table public.book_issues
  add column if not exists fine_waived boolean not null default false;
-- Jurmana jama library_payments me hi aayega (hisab me aay), par
-- kind='fine' hone se library fees ke baki me nahi ginega.
alter table public.library_payments
  add column if not exists kind text not null default 'fees'
  check (kind in ('fees','fine'));
alter table public.library_payments
  add column if not exists book_issue_id uuid
  references public.book_issues(id) on delete set null;

-- ---------- 3. Dastavej (student + library member, max 300KB) ----------
-- Har file adhiktam 300KB: photo browser me hi chhoti ho jati hai,
-- PDF 300KB se badi ho to upload nahi hogi. Isse jagah nahi bharegi.
-- Hatane par file storage se bhi hat ti hai, jagah khaali ho jati hai.
create table if not exists public.academy_documents (
  id uuid primary key default gen_random_uuid(),
  student_id uuid references public.students(id) on delete cascade,
  library_member_id uuid references public.library_members(id) on delete cascade,
  doc_type text not null default 'other'
    check (doc_type in ('aadhaar','photo','certificate','marksheet','other')),
  title text,
  storage_path text not null unique,
  file_size int not null check (file_size > 0 and file_size <= 307200),
  mime_type text,
  uploaded_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  check ((student_id is not null) <> (library_member_id is not null))
);
create index if not exists idx_academy_documents_student
  on public.academy_documents(student_id) where deleted_at is null;
create index if not exists idx_academy_documents_member
  on public.academy_documents(library_member_id) where deleted_at is null;
alter table public.academy_documents enable row level security;
-- Student ke dastavej sirf Admin/Principal; library member ke
-- dastavej Admin/Principal ke saath library-manage tick wala bhi.
drop policy if exists academy_documents_admin_all on public.academy_documents;
create policy academy_documents_admin_all on public.academy_documents
  for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists academy_documents_library_member on public.academy_documents;
create policy academy_documents_library_member on public.academy_documents
  for all to authenticated
  using (library_member_id is not null and public.has_right('library_manage'))
  with check (library_member_id is not null and public.has_right('library_manage'));

-- Private bucket: 300KB ki sakht seema database taraf se bhi.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents', 'documents', false, 307200,
        array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do update set
  public = false,
  file_size_limit = 307200,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','application/pdf'];

drop policy if exists documents_select on storage.objects;
create policy documents_select on storage.objects
  for select to authenticated
  using (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));
drop policy if exists documents_insert on storage.objects;
create policy documents_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));
drop policy if exists documents_update on storage.objects;
create policy documents_update on storage.objects
  for update to authenticated
  using (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))))
  with check (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));
drop policy if exists documents_delete on storage.objects;
create policy documents_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));

-- ---------- 4. Kisht smaran SMS prakar ----------
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card','installment_reminder'));

-- ---------- Vyavhaar tippani (schema_behaviour_notes.sql, 17 Dec 2026) ----------
-- Tathagata PSC Academy — Vyavhaar tippani (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Student ki achhi/buri baat tariq ke sath profile me. Admin/Principal
-- sabki, teacher sirf apne batch (profile_batches tick) ke student ki.
-- show_to_parent tick ho to parent portal aur parent link dono par
-- dikhti hai. SMS prakar 'behaviour_note' bhi judta hai.
-- Migration na chala ho to app tootta nahi: profile me "abhi chalu
-- nahi hai" aayega, baaki system chalega.

create table if not exists public.student_behaviour_notes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  note_date date not null default current_date,
  kind text not null default 'good' check (kind in ('good','bad')),
  note text not null check (length(trim(note)) > 0),
  show_to_parent boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_behaviour_notes_student
  on public.student_behaviour_notes(student_id, note_date desc)
  where deleted_at is null;
alter table public.student_behaviour_notes enable row level security;

-- Is student ki tippani likh/dekh sakta hai kya: Admin/Principal sab,
-- teacher sirf apne tick wale batch ke student ki.
create or replace function public.can_note_student(p_student uuid)
returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.students s
                  where s.id = p_student and s.deleted_at is null
                    and s.batch_id in (select public.my_batch_ids()));
$$;

drop policy if exists behaviour_notes_select on public.student_behaviour_notes;
create policy behaviour_notes_select on public.student_behaviour_notes
  for select to authenticated
  using (public.can_note_student(student_id)
         or (show_to_parent and deleted_at is null
             and student_id in (select public.my_student_ids())));
drop policy if exists behaviour_notes_insert on public.student_behaviour_notes;
create policy behaviour_notes_insert on public.student_behaviour_notes
  for insert to authenticated
  with check (public.can_note_student(student_id)
              and created_by = auth.uid());
-- Badalna/hatana (soft delete): Admin/Principal sabki, teacher apni likhi.
drop policy if exists behaviour_notes_update on public.student_behaviour_notes;
create policy behaviour_notes_update on public.student_behaviour_notes
  for update to authenticated
  using (public.is_admin() or created_by = auth.uid())
  with check (public.can_note_student(student_id)
              and (public.is_admin() or created_by = auth.uid()));
-- Permanent delete sirf Admin (baaki tables jaisa niyam).
drop policy if exists behaviour_notes_delete on public.student_behaviour_notes;
create policy behaviour_notes_delete on public.student_behaviour_notes
  for delete to authenticated
  using (public.is_super_admin());

-- ---------- SMS prakar: behaviour_note ----------
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card','installment_reminder',
  'behaviour_note'));

-- ---------- Parent link par vyavhaar tippani ----------
-- parent_view dobara: student ke sath show_to_parent wali tippaniyan
-- bhi (haal ki 20). Baaki sab pehle jaisa.
create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 8 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  update public.parent_links
     set view_count = view_count + 1, last_viewed_at = now()
   where id = v_link.id;

  -- Student (ek, ya family ke sab bachche)
  select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) into v_students
  from (
    select jsonb_build_object(
      'id', s.id, 'name', s.name,
      'batch', (select b.name from public.batches b where b.id = s.batch_id),
      'class_name', s.class_name,
      'admission_no', s.admission_no,
      'admission_date', s.admission_date,
      'monthly_fee', greatest(coalesce(s.fee_amount,
          (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
          - coalesce(s.discount, 0), 0),
      'month', v_month,
      'month_due', coalesce(
          (select max(f.amount_due + f.late_fee) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null),
          greatest(coalesce(s.fee_amount,
            (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
            - coalesce(s.discount, 0), 0)),
      'month_paid', coalesce(
          (select sum(f.amount_paid) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', f.month, 'amount_due', f.amount_due,
              'amount_paid', f.amount_paid, 'late_fee', f.late_fee,
              'paid_on', f.paid_on, 'method', f.method,
              'receipt_no', f.receipt_no) order by f.paid_on desc, f.created_at desc)
          from (select * from public.fees_payments
                 where student_id = s.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb),
      'exam_sheets', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', e.title, 'rows', e.rows, 'note', e.note)
            order by e.created_at desc)
          from (select * from public.exam_sheets
                 where batch_id = s.batch_id and deleted_at is null
                 order by created_at desc limit 3) e), '[]'::jsonb),
      'behaviour_notes', coalesce((
          select jsonb_agg(jsonb_build_object(
              'note_date', n.note_date, 'kind', n.kind, 'note', n.note)
            order by n.note_date desc, n.created_at desc)
          from (select * from public.student_behaviour_notes
                 where student_id = s.id and show_to_parent
                   and deleted_at is null
                 order by note_date desc, created_at desc limit 20) n),
          '[]'::jsonb),
      'attendance', jsonb_build_object(
          'month', v_month,
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and to_char(a.date, 'YYYY-MM') = v_month),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and to_char(a.date, 'YYYY-MM') = v_month),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and to_char(a.date, 'YYYY-MM') = v_month)),
      'library', (
          select jsonb_build_object('name', m.name, 'seat_no', m.seat_no,
              'fee_amount', m.fee_amount, 'month', v_month,
              'month_paid', coalesce((select sum(p.amount)
                  from public.library_payments p
                  where p.member_id = m.id and p.month = v_month
                    and p.deleted_at is null), 0),
              'payments', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'month', p.month, 'amount', p.amount,
                      'paid_on', p.paid_on, 'method', p.method,
                      'receipt_no', p.receipt_no)
                    order by p.paid_on desc, p.created_at desc)
                  from (select * from public.library_payments
                         where member_id = m.id and deleted_at is null
                         order by paid_on desc, created_at desc limit 24) p),
                  '[]'::jsonb))
          from public.library_members m
          where m.student_id = s.id and m.deleted_at is null
          order by m.active desc, m.created_at desc limit 1)
    ) as x
    from public.students s
    where s.deleted_at is null
      and (s.id = v_link.student_id
           or (v_link.family_id is not null and s.family_id = v_link.family_id))
  ) t;

  -- Library member (bahar wala member, student nahi)
  if v_link.library_member_id is not null then
    select jsonb_build_object(
      'id', m.id, 'name', m.name, 'seat_no', m.seat_no,
      'fee_amount', m.fee_amount, 'start_date', m.start_date,
      'month', v_month,
      'month_paid', coalesce((select sum(p.amount)
          from public.library_payments p
          where p.member_id = m.id and p.month = v_month
            and p.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', p.month, 'amount', p.amount,
              'paid_on', p.paid_on, 'method', p.method,
              'receipt_no', p.receipt_no)
            order by p.paid_on desc, p.created_at desc)
          from (select * from public.library_payments
                 where member_id = m.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) p),
          '[]'::jsonb))
    into v_member
    from public.library_members m
    where m.id = v_link.library_member_id and m.deleted_at is null;
  end if;

  return jsonb_build_object('ok', true, 'month', v_month,
    'students', v_students, 'library_member', v_member,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.parent_view(text) from public;
grant execute on function public.parent_view(text) to anon, authenticated;

-- ---------- Medha soochi (schema_merit_list.sql, 17 Dec 2026) ----------
-- Tathagata PSC Academy — Medha soochi (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- 1. SMS ka naya prakar 'merit_list'.
-- 2. parent_view dobara: student ke sath uske batch ke haal ke test
--    ki medha soochi (sthan, naam, ank; apna bachcha 'me' se alag).
--    Baaki sab pehle jaisa (fees slip, tithi-patrak, vyavhaar tippani).
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card','installment_reminder',
  'behaviour_note','merit_list'));

create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 8 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  update public.parent_links
     set view_count = view_count + 1, last_viewed_at = now()
   where id = v_link.id;

  -- Student (ek, ya family ke sab bachche)
  select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) into v_students
  from (
    select jsonb_build_object(
      'id', s.id, 'name', s.name,
      'batch', (select b.name from public.batches b where b.id = s.batch_id),
      'class_name', s.class_name,
      'admission_no', s.admission_no,
      'admission_date', s.admission_date,
      'monthly_fee', greatest(coalesce(s.fee_amount,
          (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
          - coalesce(s.discount, 0), 0),
      'month', v_month,
      'month_due', coalesce(
          (select max(f.amount_due + f.late_fee) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null),
          greatest(coalesce(s.fee_amount,
            (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
            - coalesce(s.discount, 0), 0)),
      'month_paid', coalesce(
          (select sum(f.amount_paid) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', f.month, 'amount_due', f.amount_due,
              'amount_paid', f.amount_paid, 'late_fee', f.late_fee,
              'paid_on', f.paid_on, 'method', f.method,
              'receipt_no', f.receipt_no) order by f.paid_on desc, f.created_at desc)
          from (select * from public.fees_payments
                 where student_id = s.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb),
      'exam_sheets', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', e.title, 'rows', e.rows, 'note', e.note)
            order by e.created_at desc)
          from (select * from public.exam_sheets
                 where batch_id = s.batch_id and deleted_at is null
                 order by created_at desc limit 3) e), '[]'::jsonb),
      'behaviour_notes', coalesce((
          select jsonb_agg(jsonb_build_object(
              'note_date', n.note_date, 'kind', n.kind, 'note', n.note)
            order by n.note_date desc, n.created_at desc)
          from (select * from public.student_behaviour_notes
                 where student_id = s.id and show_to_parent
                   and deleted_at is null
                 order by note_date desc, created_at desc limit 20) n),
          '[]'::jsonb),
      'merit', (
          select jsonb_build_object(
              'title', t.title, 'test_date', t.test_date,
              'batch', (select b.name from public.batches b
                         where b.id = t.batch_id),
              'max', coalesce((select sum((x->>'max')::numeric)
                  from jsonb_array_elements(t.subjects) x), 0),
              'rows', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'rank', r.rk, 'name', r.name, 'total', r.total,
                      'me', r.student_id = s.id) order by r.rk, r.name)
                  from (select m.student_id, st.name, m.total,
                          rank() over (order by m.total desc) as rk
                        from public.test_marks m
                        join public.students st on st.id = m.student_id
                        where m.test_id = t.id and not m.absent
                          and m.deleted_at is null
                          and st.deleted_at is null) r), '[]'::jsonb),
              'absent', coalesce((
                  select jsonb_agg(st.name order by st.name)
                  from public.test_marks m
                  join public.students st on st.id = m.student_id
                  where m.test_id = t.id and m.absent
                    and m.deleted_at is null and st.deleted_at is null),
                  '[]'::jsonb))
          from public.tests t
          where t.batch_id = s.batch_id and t.deleted_at is null
            and exists (select 1 from public.test_marks m
                         where m.test_id = t.id and m.deleted_at is null)
          order by t.test_date desc, t.created_at desc limit 1),
      'attendance', jsonb_build_object(
          'month', v_month,
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and to_char(a.date, 'YYYY-MM') = v_month),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and to_char(a.date, 'YYYY-MM') = v_month),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and to_char(a.date, 'YYYY-MM') = v_month)),
      'library', (
          select jsonb_build_object('name', m.name, 'seat_no', m.seat_no,
              'fee_amount', m.fee_amount, 'month', v_month,
              'month_paid', coalesce((select sum(p.amount)
                  from public.library_payments p
                  where p.member_id = m.id and p.month = v_month
                    and p.deleted_at is null), 0),
              'payments', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'month', p.month, 'amount', p.amount,
                      'paid_on', p.paid_on, 'method', p.method,
                      'receipt_no', p.receipt_no)
                    order by p.paid_on desc, p.created_at desc)
                  from (select * from public.library_payments
                         where member_id = m.id and deleted_at is null
                         order by paid_on desc, created_at desc limit 24) p),
                  '[]'::jsonb))
          from public.library_members m
          where m.student_id = s.id and m.deleted_at is null
          order by m.active desc, m.created_at desc limit 1)
    ) as x
    from public.students s
    where s.deleted_at is null
      and (s.id = v_link.student_id
           or (v_link.family_id is not null and s.family_id = v_link.family_id))
  ) t;

  -- Library member (bahar wala member, student nahi)
  if v_link.library_member_id is not null then
    select jsonb_build_object(
      'id', m.id, 'name', m.name, 'seat_no', m.seat_no,
      'fee_amount', m.fee_amount, 'start_date', m.start_date,
      'month', v_month,
      'month_paid', coalesce((select sum(p.amount)
          from public.library_payments p
          where p.member_id = m.id and p.month = v_month
            and p.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', p.month, 'amount', p.amount,
              'paid_on', p.paid_on, 'method', p.method,
              'receipt_no', p.receipt_no)
            order by p.paid_on desc, p.created_at desc)
          from (select * from public.library_payments
                 where member_id = m.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) p),
          '[]'::jsonb))
    into v_member
    from public.library_members m
    where m.id = v_link.library_member_id and m.deleted_at is null;
  end if;

  return jsonb_build_object('ok', true, 'month', v_month,
    'students', v_students, 'library_member', v_member,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.parent_view(text) from public;
grant execute on function public.parent_view(text) to anon, authenticated;
-- Kisne kab pravesh kiya (17 Dec 2026)
-- Har login par ek panti; soochi sirf Admin ko dikhti hai.
create table if not exists public.login_history (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid references public.profiles(id) on delete set null,
  name text,
  email text,
  role text,
  device text,
  created_at timestamptz not null default now()
);
create index if not exists idx_login_history_created
  on public.login_history (created_at desc);
alter table public.login_history enable row level security;
drop policy if exists login_history_insert on public.login_history;
create policy login_history_insert on public.login_history
  for insert to authenticated
  with check (profile_id = auth.uid());
drop policy if exists login_history_select on public.login_history;
create policy login_history_select on public.login_history
  for select to authenticated
  using (public.is_super_admin());
drop policy if exists login_history_update on public.login_history;
create policy login_history_update on public.login_history
  for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
drop policy if exists login_history_delete on public.login_history;
create policy login_history_delete on public.login_history
  for delete to authenticated
  using (public.is_super_admin());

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

-- ===== schema_parent_dashboard.sql (18 Dec 2026) =====
-- Tathagata PSC Academy — Abhibhavak link par poora dashboard (18 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- parent_view dobara: pehle ki sab jaankari (fees slip, tithi-patrak,
-- vyavhaar tippani, medha soochi) ke sath ab ye bhi:
--   profile (pravesh tariq, sakriya hai ya nahi),
--   kul upasthiti + aaj/kal ki upasthiti,
--   apne test parinaam (vishayvaar ank ke sath),
--   soochnaein, batch ki samay-saarini,
--   library se li hui kitaabein.
-- Sirf apne bachche ki jaankari — link wala niyam waisa hi hai.

create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 8 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  update public.parent_links
     set view_count = view_count + 1, last_viewed_at = now()
   where id = v_link.id;

  -- Student (ek, ya family ke sab bachche)
  select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) into v_students
  from (
    select jsonb_build_object(
      'id', s.id, 'name', s.name,
      'batch', (select b.name from public.batches b where b.id = s.batch_id),
      'class_name', s.class_name,
      'admission_no', s.admission_no,
      'admission_date', s.admission_date,
      'monthly_fee', greatest(coalesce(s.fee_amount,
          (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
          - coalesce(s.discount, 0), 0),
      'month', v_month,
      'month_due', coalesce(
          (select max(f.amount_due + f.late_fee) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null),
          greatest(coalesce(s.fee_amount,
            (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
            - coalesce(s.discount, 0), 0)),
      'month_paid', coalesce(
          (select sum(f.amount_paid) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', f.month, 'amount_due', f.amount_due,
              'amount_paid', f.amount_paid, 'late_fee', f.late_fee,
              'paid_on', f.paid_on, 'method', f.method,
              'receipt_no', f.receipt_no) order by f.paid_on desc, f.created_at desc)
          from (select * from public.fees_payments
                 where student_id = s.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb),
      'exam_sheets', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', e.title, 'rows', e.rows, 'note', e.note)
            order by e.created_at desc)
          from (select * from public.exam_sheets
                 where batch_id = s.batch_id and deleted_at is null
                 order by created_at desc limit 3) e), '[]'::jsonb),
      'behaviour_notes', coalesce((
          select jsonb_agg(jsonb_build_object(
              'note_date', n.note_date, 'kind', n.kind, 'note', n.note)
            order by n.note_date desc, n.created_at desc)
          from (select * from public.student_behaviour_notes
                 where student_id = s.id and show_to_parent
                   and deleted_at is null
                 order by note_date desc, created_at desc limit 20) n),
          '[]'::jsonb),
      'merit', (
          select jsonb_build_object(
              'title', t.title, 'test_date', t.test_date,
              'batch', (select b.name from public.batches b
                         where b.id = t.batch_id),
              'max', coalesce((select sum((x->>'max')::numeric)
                  from jsonb_array_elements(t.subjects) x), 0),
              'rows', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'rank', r.rk, 'name', r.name, 'total', r.total,
                      'me', r.student_id = s.id) order by r.rk, r.name)
                  from (select m.student_id, st.name, m.total,
                          rank() over (order by m.total desc) as rk
                        from public.test_marks m
                        join public.students st on st.id = m.student_id
                        where m.test_id = t.id and not m.absent
                          and m.deleted_at is null
                          and st.deleted_at is null) r), '[]'::jsonb),
              'absent', coalesce((
                  select jsonb_agg(st.name order by st.name)
                  from public.test_marks m
                  join public.students st on st.id = m.student_id
                  where m.test_id = t.id and m.absent
                    and m.deleted_at is null and st.deleted_at is null),
                  '[]'::jsonb))
          from public.tests t
          where t.batch_id = s.batch_id and t.deleted_at is null
            and exists (select 1 from public.test_marks m
                         where m.test_id = t.id and m.deleted_at is null)
          order by t.test_date desc, t.created_at desc limit 1),
      'active', s.active,
      'attendance_all', jsonb_build_object(
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and a.deleted_at is null),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and a.deleted_at is null),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and a.deleted_at is null),
          'today', (select a.status from public.attendance a
                     where a.student_id = s.id and a.deleted_at is null
                       and a.date = (now() at time zone 'Asia/Kolkata')::date
                     limit 1),
          'yesterday', (select a.status from public.attendance a
                     where a.student_id = s.id and a.deleted_at is null
                       and a.date = (now() at time zone 'Asia/Kolkata')::date - 1
                     limit 1)),
      'tests', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', t.title, 'test_date', t.test_date,
              'subjects', t.subjects, 'marks', m.marks,
              'total', m.total, 'percentage', m.percentage,
              'absent', m.absent,
              'max', coalesce((select sum((x->>'max')::numeric)
                  from jsonb_array_elements(t.subjects) x), 0))
            order by t.test_date desc, t.created_at desc)
          from (select * from public.test_marks
                 where student_id = s.id and deleted_at is null
                 order by created_at desc limit 20) m
          join public.tests t on t.id = m.test_id and t.deleted_at is null),
          '[]'::jsonb),
      'notices', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', n.title, 'body', n.body, 'event_date', n.event_date)
            order by n.created_at desc)
          from (select * from public.notices
                 where deleted_at is null and active
                   and audience in ('all','students')
                 order by created_at desc limit 10) n), '[]'::jsonb),
      'timetable', coalesce((
          select jsonb_agg(jsonb_build_object(
              'day_of_week', tt.day_of_week,
              'start_time', tt.start_time, 'end_time', tt.end_time,
              'subject', tt.subject, 'note', tt.note,
              'teacher', (select te.name from public.teachers te
                           where te.id = tt.teacher_id))
            order by tt.day_of_week, tt.start_time)
          from public.timetable tt
          where tt.batch_id = s.batch_id and tt.deleted_at is null
            and tt.active), '[]'::jsonb),
      'attendance', jsonb_build_object(
          'month', v_month,
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and to_char(a.date, 'YYYY-MM') = v_month),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and to_char(a.date, 'YYYY-MM') = v_month),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and to_char(a.date, 'YYYY-MM') = v_month)),
      'library', (
          select jsonb_build_object('name', m.name, 'seat_no', m.seat_no,
              'fee_amount', m.fee_amount, 'month', v_month,
              'month_paid', coalesce((select sum(p.amount)
                  from public.library_payments p
                  where p.member_id = m.id and p.month = v_month
                    and p.deleted_at is null), 0),
              'payments', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'month', p.month, 'amount', p.amount,
                      'paid_on', p.paid_on, 'method', p.method,
                      'receipt_no', p.receipt_no)
                    order by p.paid_on desc, p.created_at desc)
                  from (select * from public.library_payments
                         where member_id = m.id and deleted_at is null
                         order by paid_on desc, created_at desc limit 24) p),
                  '[]'::jsonb))
              ,'books', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'title', bk.title, 'author', bk.author,
                      'issue_date', i.issue_date, 'due_date', i.due_date)
                    order by i.due_date)
                  from public.book_issues i
                  join public.books bk on bk.id = i.book_id
                  where i.member_id = m.id and i.status = 'issued'
                    and i.deleted_at is null), '[]'::jsonb)
          from public.library_members m
          where m.student_id = s.id and m.deleted_at is null
          order by m.active desc, m.created_at desc limit 1)
    ) as x
    from public.students s
    where s.deleted_at is null
      and (s.id = v_link.student_id
           or (v_link.family_id is not null and s.family_id = v_link.family_id))
  ) t;

  -- Library member (bahar wala member, student nahi)
  if v_link.library_member_id is not null then
    select jsonb_build_object(
      'id', m.id, 'name', m.name, 'seat_no', m.seat_no,
      'fee_amount', m.fee_amount, 'start_date', m.start_date,
      'month', v_month,
      'month_paid', coalesce((select sum(p.amount)
          from public.library_payments p
          where p.member_id = m.id and p.month = v_month
            and p.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', p.month, 'amount', p.amount,
              'paid_on', p.paid_on, 'method', p.method,
              'receipt_no', p.receipt_no)
            order by p.paid_on desc, p.created_at desc)
          from (select * from public.library_payments
                 where member_id = m.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) p),
          '[]'::jsonb))
    into v_member
    from public.library_members m
    where m.id = v_link.library_member_id and m.deleted_at is null;
  end if;

  return jsonb_build_object('ok', true, 'month', v_month,
    'students', v_students, 'library_member', v_member,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.parent_view(text) from public;
grant execute on function public.parent_view(text) to anon, authenticated;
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
