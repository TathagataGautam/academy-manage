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
