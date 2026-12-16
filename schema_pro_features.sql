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
