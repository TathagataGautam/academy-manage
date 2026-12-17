-- Tathagata PSC Academy — Fees kisht + Library jurmana + Dastavej
-- (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema (profiles/students/library/sms_queue/storage photos
-- wale hisse, khaas taur par has_right) chale hone chahiye.
-- Migration na chala ho to app tootta nahi: kisht/dastavej screen par
-- "abhi chalu nahi hai" aayega, kitab wapsi bina jurmana दर्ज hue hogi.

-- ---------- 1. Fees ki kisht ----------
-- Kab kitna lena hai. Jama normal fees_payments se hota hai, yahan
-- sirf paid_amount/receipt judta hai — hisab dohra nahi hota.
create table if not exists public.fee_installments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  amount numeric(10,2) not null check (amount > 0),
  due_date date not null,
  note text,
  paid_amount numeric(10,2) not null default 0 check (paid_amount >= 0),
  paid_on date,
  receipt_no text,
  status text not null default 'pending' check (status in ('pending','waived')),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_fee_installments_due
  on public.fee_installments(due_date) where deleted_at is null;
create index if not exists idx_fee_installments_student
  on public.fee_installments(student_id) where deleted_at is null;
alter table public.fee_installments enable row level security;
drop policy if exists fee_installments_admin_all on public.fee_installments;
create policy fee_installments_admin_all on public.fee_installments
  for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ---------- 2. Library jurmana ----------
-- Dar Admin library setting se badalta hai; 0 = jurmana band.
-- Default 5 rupaye prati din, chhoot ke din 0.
alter table public.library_settings
  add column if not exists fine_per_day numeric(10,2) not null default 5;
alter table public.library_settings
  add column if not exists fine_grace_days int not null default 0
  check (fine_grace_days >= 0);
alter table public.book_issues
  add column if not exists fine_amount numeric(10,2) not null default 0;
alter table public.book_issues
  add column if not exists fine_paid numeric(10,2) not null default 0;
alter table public.book_issues
  add column if not exists fine_waived boolean not null default false;
-- Jurmana jama library_payments me hi aayega (hisab me aay), par
-- kind='fine' hone se library fees ke baki me nahi ginega.
alter table public.library_payments
  add column if not exists kind text not null default 'fees'
  check (kind in ('fees','fine'));
alter table public.library_payments
  add column if not exists book_issue_id uuid
  references public.book_issues(id) on delete set null;

-- ---------- 3. Dastavej (student + library member, max 300KB) ----------
-- Har file adhiktam 300KB: photo browser me hi chhoti ho jati hai,
-- PDF 300KB se badi ho to upload nahi hogi. Isse jagah nahi bharegi.
-- Hatane par file storage se bhi hat ti hai, jagah khaali ho jati hai.
create table if not exists public.academy_documents (
  id uuid primary key default gen_random_uuid(),
  student_id uuid references public.students(id) on delete cascade,
  library_member_id uuid references public.library_members(id) on delete cascade,
  doc_type text not null default 'other'
    check (doc_type in ('aadhaar','photo','certificate','marksheet','other')),
  title text,
  storage_path text not null unique,
  file_size int not null check (file_size > 0 and file_size <= 307200),
  mime_type text,
  uploaded_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  check ((student_id is not null) <> (library_member_id is not null))
);
create index if not exists idx_academy_documents_student
  on public.academy_documents(student_id) where deleted_at is null;
create index if not exists idx_academy_documents_member
  on public.academy_documents(library_member_id) where deleted_at is null;
alter table public.academy_documents enable row level security;
-- Student ke dastavej sirf Admin/Principal; library member ke
-- dastavej Admin/Principal ke saath library-manage tick wala bhi.
drop policy if exists academy_documents_admin_all on public.academy_documents;
create policy academy_documents_admin_all on public.academy_documents
  for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists academy_documents_library_member on public.academy_documents;
create policy academy_documents_library_member on public.academy_documents
  for all to authenticated
  using (library_member_id is not null and public.has_right('library_manage'))
  with check (library_member_id is not null and public.has_right('library_manage'));

-- Private bucket: 300KB ki sakht seema database taraf se bhi.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents', 'documents', false, 307200,
        array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do update set
  public = false,
  file_size_limit = 307200,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','application/pdf'];

drop policy if exists documents_select on storage.objects;
create policy documents_select on storage.objects
  for select to authenticated
  using (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));
drop policy if exists documents_insert on storage.objects;
create policy documents_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));
drop policy if exists documents_update on storage.objects;
create policy documents_update on storage.objects
  for update to authenticated
  using (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))))
  with check (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));
drop policy if exists documents_delete on storage.objects;
create policy documents_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'documents' and (public.is_admin()
    or ((storage.foldername(name))[1] = 'members'
        and public.has_right('library_manage'))));

-- ---------- 4. Kisht smaran SMS prakar ----------
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card','installment_reminder'));
