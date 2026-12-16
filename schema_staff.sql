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
