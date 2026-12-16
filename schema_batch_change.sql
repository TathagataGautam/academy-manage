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
