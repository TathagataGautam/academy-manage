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
