-- Tathagata PSC Academy — Teacher Attendance (Phase 1.7) migration
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Phase 1 + staff schema (teachers/profiles/is_admin/is_active_user/is_staff)
-- pehle chala hona chahiye.
-- Iske baad app me Teaching + Non-Teaching attendance ek hi screen par,
-- ek hi Save button se lagegi.

create table public.teacher_attendance (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.teachers(id) on delete cascade,
  date date not null default current_date,
  status text not null check (status in ('present','absent','leave','half_day')),
  marked_by uuid references public.profiles(id),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (teacher_id, date)
);

create index idx_teacher_attendance_date on public.teacher_attendance(date, teacher_id);

-- ---------- Row Level Security ----------
alter table public.teacher_attendance enable row level security;

-- Admin sab; teacher/staff login sirf dekhe (apni attendance khud nahi lagayega)
create policy teacher_attendance_admin_all on public.teacher_attendance for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy teacher_attendance_select on public.teacher_attendance for select to authenticated
  using (public.is_active_user());

-- Attendance lagana/sudharna: Admin ya staff login (clerk) — teacher nahi
create policy teacher_attendance_staff_insert on public.teacher_attendance for insert to authenticated
  with check (public.is_staff());
create policy teacher_attendance_staff_update on public.teacher_attendance for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
