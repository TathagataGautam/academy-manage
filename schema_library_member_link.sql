-- Tathagata PSC Academy — Library sadasya ke link par kitaabein + jurmana (19 Dec 2026)
-- parent_view waisa hi, sirf library_member hisse me li hui kitaabein
-- (vaapsi tarikh ke saath) aur baki jurmana joda gaya.
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- parent_view dobara: pehle ki sab jaankari (fees slip, tithi-patrak,
-- vyavhaar tippani, medha soochi) ke sath ab ye bhi:
--   profile (pravesh tariq, sakriya hai ya nahi),
--   kul upasthiti + aaj/kal ki upasthiti,
--   apne test parinaam (vishayvaar ank ke sath),
--   soochnaein, batch ki samay-saarini,
--   library se li hui kitaabein.
-- Sirf apne bachche ki jaankari — link wala niyam waisa hi hai.

drop function if exists public.parent_view(text);
create function public.parent_view(p_token text)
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
      'merit', (
          select jsonb_build_object(
              'title', t.title, 'test_date', t.test_date,
              'batch', (select b.name from public.batches b
                         where b.id = t.batch_id),
              'max', coalesce((select sum((x->>'max')::numeric)
                  from jsonb_array_elements(t.subjects) x), 0),
              'rows', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'rank', r.rk, 'name', r.name, 'total', r.total,
                      'me', r.student_id = s.id) order by r.rk, r.name)
                  from (select m.student_id, st.name, m.total,
                          rank() over (order by m.total desc) as rk
                        from public.test_marks m
                        join public.students st on st.id = m.student_id
                        where m.test_id = t.id and not m.absent
                          and m.deleted_at is null
                          and st.deleted_at is null) r), '[]'::jsonb),
              'absent', coalesce((
                  select jsonb_agg(st.name order by st.name)
                  from public.test_marks m
                  join public.students st on st.id = m.student_id
                  where m.test_id = t.id and m.absent
                    and m.deleted_at is null and st.deleted_at is null),
                  '[]'::jsonb))
          from public.tests t
          where t.batch_id = s.batch_id and t.deleted_at is null
            and exists (select 1 from public.test_marks m
                         where m.test_id = t.id and m.deleted_at is null)
          order by t.test_date desc, t.created_at desc limit 1),
      'active', s.active,
      'attendance_all', jsonb_build_object(
          'present', (select count(*) from public.attendance a
                       where a.student_id = s.id and a.status = 'present'
                         and a.deleted_at is null),
          'absent', (select count(*) from public.attendance a
                      where a.student_id = s.id and a.status = 'absent'
                        and a.deleted_at is null),
          'leave', (select count(*) from public.attendance a
                     where a.student_id = s.id and a.status = 'leave'
                       and a.deleted_at is null),
          'today', (select a.status from public.attendance a
                     where a.student_id = s.id and a.deleted_at is null
                       and a.date = (now() at time zone 'Asia/Kolkata')::date
                     limit 1),
          'yesterday', (select a.status from public.attendance a
                     where a.student_id = s.id and a.deleted_at is null
                       and a.date = (now() at time zone 'Asia/Kolkata')::date - 1
                     limit 1)),
      'tests', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', t.title, 'test_date', t.test_date,
              'subjects', t.subjects, 'marks', m.marks,
              'total', m.total, 'percentage', m.percentage,
              'absent', m.absent,
              'max', coalesce((select sum((x->>'max')::numeric)
                  from jsonb_array_elements(t.subjects) x), 0))
            order by t.test_date desc, t.created_at desc)
          from (select * from public.test_marks
                 where student_id = s.id and deleted_at is null
                 order by created_at desc limit 20) m
          join public.tests t on t.id = m.test_id and t.deleted_at is null),
          '[]'::jsonb),
      'notices', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', n.title, 'body', n.body, 'event_date', n.event_date)
            order by n.created_at desc)
          from (select * from public.notices
                 where deleted_at is null and active
                   and audience in ('all','students')
                 order by created_at desc limit 10) n), '[]'::jsonb),
      'timetable', coalesce((
          select jsonb_agg(jsonb_build_object(
              'day_of_week', tt.day_of_week,
              'start_time', tt.start_time, 'end_time', tt.end_time,
              'subject', tt.subject, 'note', tt.note,
              'teacher', (select te.name from public.teachers te
                           where te.id = tt.teacher_id))
            order by tt.day_of_week, tt.start_time)
          from public.timetable tt
          where tt.batch_id = s.batch_id and tt.deleted_at is null
            and tt.active), '[]'::jsonb),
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
              ,'books', coalesce((
                  select jsonb_agg(jsonb_build_object(
                      'title', bk.title, 'author', bk.author,
                      'issue_date', i.issue_date, 'due_date', i.due_date)
                    order by i.due_date)
                  from public.book_issues i
                  join public.books bk on bk.id = i.book_id
                  where i.member_id = m.id and i.status = 'issued'
                    and i.deleted_at is null), '[]'::jsonb)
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
          '[]'::jsonb),
      'books', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', bk.title, 'author', bk.author,
              'issue_date', i.issue_date, 'due_date', i.due_date)
            order by i.due_date)
          from public.book_issues i
          join public.books bk on bk.id = i.book_id
          where i.member_id = m.id and i.status = 'issued'
            and i.deleted_at is null), '[]'::jsonb),
      'fine_due', coalesce((select sum(greatest(
              coalesce(i.fine_amount,0) - coalesce(i.fine_paid,0), 0))
          from public.book_issues i
          where i.member_id = m.id and i.deleted_at is null
            and coalesce(i.fine_waived,false) = false), 0),
      'active', m.active,
      'attendance', jsonb_build_object(
        'present', (select count(*) from public.library_attendance a
          where a.member_id = m.id and a.status='present' and a.deleted_at is null),
        'absent', (select count(*) from public.library_attendance a
          where a.member_id = m.id and a.status='absent' and a.deleted_at is null),
        'leave', (select count(*) from public.library_attendance a
          where a.member_id = m.id and a.status='leave' and a.deleted_at is null),
        'month_present', (select count(*) from public.library_attendance a
          where a.member_id = m.id and a.status='present' and a.deleted_at is null
            and to_char(a.date,'YYYY-MM') = v_month),
        'month_absent', (select count(*) from public.library_attendance a
          where a.member_id = m.id and a.status='absent' and a.deleted_at is null
            and to_char(a.date,'YYYY-MM') = v_month),
        'today', (select a.status from public.library_attendance a
          where a.member_id = m.id and a.date = current_date and a.deleted_at is null),
        'yesterday', (select a.status from public.library_attendance a
          where a.member_id = m.id and a.date = current_date - 1 and a.deleted_at is null)),
      'fees_months', coalesce((
          select jsonb_agg(jsonb_build_object(
              'month', to_char(g.d,'YYYY-MM'), 'expected', m.fee_amount,
              'paid', coalesce((select sum(p.amount) from public.library_payments p
                where p.member_id = m.id and p.deleted_at is null
                  and p.month = to_char(g.d,'YYYY-MM')
                  and coalesce(p.kind,'fees') = 'fees'),0))
            order by g.d desc)
          from generate_series(
            date_trunc('month', current_date) - interval '11 months',
            date_trunc('month', current_date), interval '1 month') g(d)
          where to_char(g.d,'YYYY-MM') >= coalesce(to_char(m.start_date,'YYYY-MM'),'0000-00')),
        '[]'::jsonb),
      'notices', coalesce((
          select jsonb_agg(jsonb_build_object(
              'title', n.title, 'body', n.body, 'event_date', n.event_date)
            order by n.created_at desc)
          from (select * from public.notices
                 where deleted_at is null and active = true
                   and audience in ('all','students')
                 order by created_at desc limit 10) n),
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

-- Haath se link bhejne ka naya SMS prakar
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card','installment_reminder',
  'behaviour_note','merit_list','library_link'));
