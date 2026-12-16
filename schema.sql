-- Tathagata PSC Academy Management System — Phase 1 schema
-- Supabase SQL Editor me poora paste karke Run karo. Ek hi baar chalana hai.
-- Dobara chalane par "already exists" error aa sakta hai — data ko nuksan nahi hoga.

create extension if not exists pgcrypto;

-- ---------- Tables ----------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  role text not null check (role in ('admin','teacher')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.batches (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  timing text,
  days text,
  fee_amount numeric(10,2) not null default 0,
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
