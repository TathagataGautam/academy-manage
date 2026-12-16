-- Student extra fields — 16 Dec 2026 (Admission/Contact report import ke liye)
-- Supabase SQL Editor me ek baar Run karo, phir import_students.sql chalao.
alter table public.students add column if not exists admission_no text;
alter table public.students add column if not exists father_name text;
alter table public.students add column if not exists mother_name text;
alter table public.students add column if not exists father_mobile text;
alter table public.students add column if not exists mother_mobile text;
alter table public.students add column if not exists father_occupation text;
alter table public.students add column if not exists mother_occupation text;
alter table public.students add column if not exists dob date;
alter table public.students add column if not exists gender text;
alter table public.students add column if not exists religion text;
alter table public.students add column if not exists category text;
alter table public.students add column if not exists discount numeric(10,2) not null default 0;
create unique index if not exists idx_students_admission_no
  on public.students(admission_no) where admission_no is not null and deleted_at is null;
