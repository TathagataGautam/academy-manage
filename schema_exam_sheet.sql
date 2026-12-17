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
