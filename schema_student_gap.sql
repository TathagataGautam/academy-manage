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
