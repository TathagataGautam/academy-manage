-- Tathagata Library — Phase 1.5 migration
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Phase 1 schema (profiles/students/is_admin/is_active_user) pehle chala hona chahiye.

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
