-- Tathagata PSC Academy — Vyavhaar tippani (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Student ki achhi/buri baat tariq ke sath profile me. Admin/Principal
-- sabki, teacher sirf apne batch (profile_batches tick) ke student ki.
-- show_to_parent tick ho to parent portal aur parent link dono par
-- dikhti hai. SMS prakar 'behaviour_note' bhi judta hai.
-- Migration na chala ho to app tootta nahi: profile me "abhi chalu
-- nahi hai" aayega, baaki system chalega.

create table if not exists public.student_behaviour_notes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  note_date date not null default current_date,
  kind text not null default 'good' check (kind in ('good','bad')),
  note text not null check (length(trim(note)) > 0),
  show_to_parent boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_behaviour_notes_student
  on public.student_behaviour_notes(student_id, note_date desc)
  where deleted_at is null;
alter table public.student_behaviour_notes enable row level security;

-- Is student ki tippani likh/dekh sakta hai kya: Admin/Principal sab,
-- teacher sirf apne tick wale batch ke student ki.
create or replace function public.can_note_student(p_student uuid)
returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.students s
                  where s.id = p_student and s.deleted_at is null
                    and s.batch_id in (select public.my_batch_ids()));
$$;

drop policy if exists behaviour_notes_select on public.student_behaviour_notes;
create policy behaviour_notes_select on public.student_behaviour_notes
  for select to authenticated
  using (public.can_note_student(student_id)
         or (show_to_parent and deleted_at is null
             and student_id in (select public.my_student_ids())));
drop policy if exists behaviour_notes_insert on public.student_behaviour_notes;
create policy behaviour_notes_insert on public.student_behaviour_notes
  for insert to authenticated
  with check (public.can_note_student(student_id)
              and created_by = auth.uid());
-- Badalna/hatana (soft delete): Admin/Principal sabki, teacher apni likhi.
drop policy if exists behaviour_notes_update on public.student_behaviour_notes;
create policy behaviour_notes_update on public.student_behaviour_notes
  for update to authenticated
  using (public.is_admin() or created_by = auth.uid())
  with check (public.can_note_student(student_id)
              and (public.is_admin() or created_by = auth.uid()));
-- Permanent delete sirf Admin (baaki tables jaisa niyam).
drop policy if exists behaviour_notes_delete on public.student_behaviour_notes;
create policy behaviour_notes_delete on public.student_behaviour_notes
  for delete to authenticated
  using (public.is_super_admin());

-- ---------- SMS prakar: behaviour_note ----------
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card','installment_reminder',
  'behaviour_note'));

-- ---------- Parent link par vyavhaar tippani ----------
-- parent_view dobara: student ke sath show_to_parent wali tippaniyan
-- bhi (haal ki 20). Baaki sab pehle jaisa.
create or replace function public.parent_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_students jsonb := '[]'::jsonb;
  v_member jsonb := null;
  v_month text := to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM');
begin
  if p_token is null or length(p_token) < 8 then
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
      'exam_sheets', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', e.title, 'rows', e.rows, 'note', e.note)
            order by e.created_at desc)
          from (select * from public.exam_sheets
                 where batch_id = s.batch_id and deleted_at is null
                 order by created_at desc limit 3) e), '[]'::jsonb),
      'behaviour_notes', coalesce((
          select jsonb_agg(jsonb_build_object(
              'note_date', n.note_date, 'kind', n.kind, 'note', n.note)
            order by n.note_date desc, n.created_at desc)
          from (select * from public.student_behaviour_notes
                 where student_id = s.id and show_to_parent
                   and deleted_at is null
                 order by note_date desc, created_at desc limit 20) n),
          '[]'::jsonb),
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
