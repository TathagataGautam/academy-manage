-- Tathagata PSC Academy — Parent slip link (bina login, token) +
-- SIM SMS queue (Android app se auto SMS) — 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (students, batches,
-- fees_payments, attendance, library_members, library_payments,
-- families, is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_employee, has_right, my_batch_ids).
--
-- Design:
-- * SMS me short standard message + Details link jata hai:
--   https://manage.tathagatapsc.in/?p=<token>
--   Link khulte hi bina login parent ko sirf apne bachche ki
--   fees slip / baki / attendance (library member ko library
--   fees slip / baki) dikhta hai. Token 128-bit random hai,
--   database me sirf uska SHA-256 hash save hota hai — token
--   kahin se leak ho jaye to bhi purana link Admin band
--   (revoke) kar sakta hai, aur har link ki expiry hoti hai
--   (default 180 din, app me badal sakte ho).
-- * sms_queue: admission / fees jama / partial / reminder /
--   library fees par website ek pending SMS bana deti hai.
--   Android app (Tathagata ke phone, SIM wala) khula ho to
--   wahi SMS SIM se apne aap chala jata hai aur queue me
--   sent mark ho jata hai. Website par ho to pending list
--   me one-tap SMS button dikhta hai, ya app khulte hi
--   pending SMS apne aap bhej diye jate hain.
-- Migration na chala ho to app tootta nahi — SMS hisse par
-- notice dikhega, baaki system chalta rahega.

-- ---------- Parent link (token sirf hash me save) ----------
create table if not exists public.parent_links (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique,
  student_id uuid references public.students(id) on delete cascade,
  library_member_id uuid references public.library_members(id) on delete cascade,
  family_id uuid references public.families(id) on delete cascade,
  label text,                            -- kis kaam ke liye bana (fees/reminder...)
  expires_at timestamptz not null default (now() + interval '180 days'),
  revoked_at timestamptz,
  view_count int not null default 0,
  last_viewed_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  check (student_id is not null or library_member_id is not null
         or family_id is not null)
);
create index if not exists idx_parent_links_student
  on public.parent_links(student_id) where student_id is not null;
create index if not exists idx_parent_links_member
  on public.parent_links(library_member_id) where library_member_id is not null;
create index if not exists idx_parent_links_family
  on public.parent_links(family_id) where family_id is not null;

-- ---------- SMS queue ----------
create table if not exists public.sms_queue (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder')),
  student_id uuid references public.students(id) on delete set null,
  library_member_id uuid references public.library_members(id) on delete set null,
  family_id uuid references public.families(id) on delete set null,
  parent_link_id uuid references public.parent_links(id) on delete set null,
  mobile text not null,
  message text not null,
  month text,                            -- 'YYYY-MM' jis mahine ka SMS hai
  dedupe_key text,                       -- ek hi SMS do baar na bane
  status text not null default 'pending'
    check (status in ('pending','sent','failed','cancelled')),
  sent_at timestamptz,
  sent_via text,                         -- 'app' (SIM) / 'manual' (one-tap)
  error text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_sms_queue_status
  on public.sms_queue(status, created_at);
-- Ek dedupe_key ka ek hi pending/sent SMS (cancelled/failed dobara ban sakta hai)
create unique index if not exists idx_sms_queue_dedupe
  on public.sms_queue(dedupe_key)
  where dedupe_key is not null and status in ('pending','sent');

-- ---------- Link banana: token sirf ek baar wapas milta hai ----------
-- Admin/Principal kisi ka bhi; teacher sirf apne batch ke student ka;
-- library manage wala library member ka.
create or replace function public.create_parent_link(
  p_student uuid default null,
  p_member uuid default null,
  p_family uuid default null,
  p_days int default 180,
  p_label text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_row public.parent_links;
begin
  if not public.is_employee() then
    raise exception 'Login zaroori hai';
  end if;
  if p_student is null and p_member is null and p_family is null then
    raise exception 'Student / member / family me se ek chuno';
  end if;
  if not public.is_admin() then
    if p_student is not null and not exists (
      select 1 from public.students s
      where s.id = p_student and s.batch_id in (select public.my_batch_ids())) then
      raise exception 'Is student ka link banane ka right nahi hai';
    end if;
    if p_member is not null and not public.has_right('library_manage') then
      raise exception 'Library member ka link banane ka right nahi hai';
    end if;
    if p_family is not null then
      raise exception 'Family link sirf Admin/Principal bana sakta hai';
    end if;
  end if;
  -- 128-bit random token (uuid ke 32 hex akshar)
  v_token := replace(gen_random_uuid()::text, '-', '');
  insert into public.parent_links
    (token_hash, student_id, library_member_id, family_id, label,
     expires_at, created_by)
  values
    (encode(sha256(convert_to(v_token, 'utf8')), 'hex'),
     p_student, p_member, p_family, p_label,
     now() + make_interval(days => greatest(coalesce(p_days, 180), 1)),
     auth.uid())
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'token', v_token,
    'expires_at', v_row.expires_at);
end $$;
revoke all on function public.create_parent_link(uuid, uuid, uuid, int, text) from public;
grant execute on function public.create_parent_link(uuid, uuid, uuid, int, text) to authenticated;

-- ---------- Bina login parent view: sirf token wala data ----------
create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 16 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  update public.parent_links
     set view_count = view_count + 1, last_viewed_at = now()
   where id = v_link.id;

  -- Student (ek, ya family ke sab bachche)
  select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) into v_students
  from (
    select jsonb_build_object(
      'id', s.id, 'name', s.name,
      'batch', (select b.name from public.batches b where b.id = s.batch_id),
      'class_name', s.class_name,
      'admission_no', s.admission_no,
      'admission_date', s.admission_date,
      'monthly_fee', greatest(coalesce(s.fee_amount,
          (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
          - coalesce(s.discount, 0), 0),
      'month', v_month,
      'month_due', coalesce(
          (select max(f.amount_due + f.late_fee) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null),
          greatest(coalesce(s.fee_amount,
            (select b.monthly_fee from public.batches b where b.id = s.batch_id), 0)
            - coalesce(s.discount, 0), 0)),
      'month_paid', coalesce(
          (select sum(f.amount_paid) from public.fees_payments f
            where f.student_id = s.id and f.month = v_month
              and f.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', f.month, 'amount_due', f.amount_due,
              'amount_paid', f.amount_paid, 'late_fee', f.late_fee,
              'paid_on', f.paid_on, 'method', f.method,
              'receipt_no', f.receipt_no) order by f.paid_on desc, f.created_at desc)
          from (select * from public.fees_payments
                 where student_id = s.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb),
      'attendance', jsonb_build_object(
          'month', v_month,
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and to_char(a.date, 'YYYY-MM') = v_month),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and to_char(a.date, 'YYYY-MM') = v_month),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and to_char(a.date, 'YYYY-MM') = v_month)),
      'library', (
          select jsonb_build_object('name', m.name, 'seat_no', m.seat_no,
              'fee_amount', m.fee_amount, 'month', v_month,
              'month_paid', coalesce((select sum(p.amount)
                  from public.library_payments p
                  where p.member_id = m.id and p.month = v_month
                    and p.deleted_at is null), 0),
              'payments', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'month', p.month, 'amount', p.amount,
                      'paid_on', p.paid_on, 'method', p.method,
                      'receipt_no', p.receipt_no)
                    order by p.paid_on desc, p.created_at desc)
                  from (select * from public.library_payments
                         where member_id = m.id and deleted_at is null
                         order by paid_on desc, created_at desc limit 24) p),
                  '[]'::jsonb))
          from public.library_members m
          where m.student_id = s.id and m.deleted_at is null
          order by m.active desc, m.created_at desc limit 1)
    ) as x
    from public.students s
    where s.deleted_at is null
      and (s.id = v_link.student_id
           or (v_link.family_id is not null and s.family_id = v_link.family_id))
  ) t;

  -- Library member (bahar wala member, student nahi)
  if v_link.library_member_id is not null then
    select jsonb_build_object(
      'id', m.id, 'name', m.name, 'seat_no', m.seat_no,
      'fee_amount', m.fee_amount, 'start_date', m.start_date,
      'month', v_month,
      'month_paid', coalesce((select sum(p.amount)
          from public.library_payments p
          where p.member_id = m.id and p.month = v_month
            and p.deleted_at is null), 0),
      'payments', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', p.month, 'amount', p.amount,
              'paid_on', p.paid_on, 'method', p.method,
              'receipt_no', p.receipt_no)
            order by p.paid_on desc, p.created_at desc)
          from (select * from public.library_payments
                 where member_id = m.id and deleted_at is null
                 order by paid_on desc, created_at desc limit 24) p),
          '[]'::jsonb))
    into v_member
    from public.library_members m
    where m.id = v_link.library_member_id and m.deleted_at is null;
  end if;

  return jsonb_build_object('ok', true, 'month', v_month,
    'students', v_students, 'library_member', v_member,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.parent_view(text) from public;
grant execute on function public.parent_view(text) to anon, authenticated;

-- ---------- Row Level Security ----------
alter table public.parent_links enable row level security;
alter table public.sms_queue enable row level security;

-- Parent links: Admin/Principal sab dekhe/band kare; library manage
-- wala sirf library member ke link. Banana sirf RPC se hota hai.
drop policy if exists parent_links_select on public.parent_links;
drop policy if exists parent_links_update on public.parent_links;
drop policy if exists parent_links_super_delete on public.parent_links;
create policy parent_links_select on public.parent_links
  for select to authenticated
  using (public.is_admin()
         or (library_member_id is not null
             and public.has_right('library_manage')));
create policy parent_links_update on public.parent_links
  for update to authenticated
  using (public.is_admin()
         or (library_member_id is not null
             and public.has_right('library_manage')))
  with check (public.is_admin()
         or (library_member_id is not null
             and public.has_right('library_manage')));
create policy parent_links_super_delete on public.parent_links
  for delete to authenticated using (public.is_super_admin());

-- SMS queue: employee (Admin/Principal/Teacher/Staff) bana/dekh/
-- sent-mark kar sakta hai; student/parent portal ko kuch nahi.
-- Permanent delete sirf Admin.
drop policy if exists sms_queue_select on public.sms_queue;
drop policy if exists sms_queue_insert on public.sms_queue;
drop policy if exists sms_queue_update on public.sms_queue;
drop policy if exists sms_queue_super_delete on public.sms_queue;
create policy sms_queue_select on public.sms_queue
  for select to authenticated using (public.is_employee());
create policy sms_queue_insert on public.sms_queue
  for insert to authenticated with check (public.is_employee());
create policy sms_queue_update on public.sms_queue
  for update to authenticated
  using (public.is_employee()) with check (public.is_employee());
create policy sms_queue_super_delete on public.sms_queue
  for delete to authenticated using (public.is_super_admin());

-- Anon (bina login) ke liye table par koi policy nahi = kuch nahi
-- dikhega. Parent sirf parent_view(token) RPC se apna data dekhega.
