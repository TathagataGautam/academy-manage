-- Tathagata PSC Academy — eSkooly se aage (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (batches, fees_payments, attendance,
-- staff_payments, is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_active_user).
--
-- Kya banta hai:
-- * fee_heads: Admission/Registration/Books/Notes/Test Series/Fine/Other
--   ki preset rakam — batch_id null = sab batch ke liye, batch_id ho to
--   sirf us batch ke liye (batch wali rakam sab-batch wali par bhari).
-- * fees_payments.heads (jsonb) + previous_balance: receipt par heads aur
--   pichhla baki alag-alag dikhe.
-- * attendance.remark: chhutti ka kaaran (optional).
-- * staff_payments.bonus + deduction: salary slip par alag dikhe,
--   amount me net (rakam + bonus - katauti) rahega.
-- Migration na chala ho to app tootta nahi — heads haath se bhar sakte ho,
-- remark/bonus screen par rahenge par save nahi honge, notice dikhega.

-- ---------- Fee Heads (Particulars) ----------
create table if not exists public.fee_heads (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid references public.batches(id) on delete cascade, -- null = sab batch
  head text not null check (head in
    ('Admission','Registration','Books','Notes','Test Series','Fine','Other')),
  amount numeric(10,2) not null default 0 check (amount >= 0),
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Ek head ek batch (ya sab-batch) ke liye ek hi baar
create unique index if not exists idx_fee_heads_batch_head
  on public.fee_heads(coalesce(batch_id, '00000000-0000-0000-0000-000000000000'::uuid), head)
  where deleted_at is null;

-- Sab-batch wale 7 head 0 rakam se bana do (Admin app se rakam bharega)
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
-- Fees jama karne wale sab login heads dekh sakein; tay Admin/Principal karein
create policy fee_heads_select on public.fee_heads for select to authenticated
  using (public.is_active_user());
create policy fee_heads_admin_insert on public.fee_heads for insert to authenticated
  with check (public.is_admin());
create policy fee_heads_admin_update on public.fee_heads for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy fee_heads_super_delete on public.fee_heads for delete to authenticated
  using (public.is_super_admin());

-- ---------- Fees: heads + previous balance ----------
alter table public.fees_payments
  add column if not exists heads jsonb not null default '[]'::jsonb;
alter table public.fees_payments
  add column if not exists previous_balance numeric(10,2) not null default 0;
comment on column public.fees_payments.heads is
  'Is jama me liye gaye fee heads: [{"head":"Books","amount":300}]';
comment on column public.fees_payments.previous_balance is
  'Pichhle mahine ka baki jo is mahine ke total me juda tha';

-- ---------- Attendance: chhutti ka kaaran ----------
alter table public.attendance
  add column if not exists remark text;
comment on column public.attendance.remark is
  'Chhutti ka kaaran (optional), sirf leave par';

-- ---------- Salary: bonus + katauti ----------
alter table public.staff_payments
  add column if not exists bonus numeric(10,2) not null default 0;
alter table public.staff_payments
  add column if not exists deduction numeric(10,2) not null default 0;
comment on column public.staff_payments.bonus is
  'Bonus jo net rakam (amount) me juda hai';
comment on column public.staff_payments.deduction is
  'Katauti jo net rakam (amount) me se ghata hai';

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
