-- ============================================================
-- Chhota SMS: ek SMS ek hi gine (17 Dec 2026, Tathagata)
-- Link ka token 32 akshar se 10 akshar (base62, ~59-bit random),
-- isliye SMS me link chhota aata hai: manage.tathagatapsc.in/?<token>
-- Purane lambe token wale link bhi chalte rahenge (hash wahi hai,
-- sirf naye token chhote bante hain). Parent view me ab batch ka
-- pariksha tithi-patrak bhi dikhega, taaki SMS me sirf suchna aur
-- link jaye, tariqein link par dikhen.
-- Supabase SQL Editor me ek baar chalaiye. Dobara chalane par bhi
-- surakshit hai. Ye na chale to SMS lambe token ke saath jayega
-- (2 SMS gin sakta hai), baaki sab chalta rahega.
-- ============================================================

-- ---------- 10 akshar ka random token (base62) ----------
create or replace function public.sms_short_token()
returns text
language plpgsql volatile set search_path = public as $$
declare
  v_alphabet constant text :=
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  v_out text := '';
  v_bytes bytea;
  i int;
  b int;
begin
  while length(v_out) < 10 loop
    v_bytes := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    for i in 0..15 loop
      b := get_byte(v_bytes, i);
      if b < 248 then   -- 248 = 62*4, isliye har akshar barabar sambhav
        v_out := v_out || substr(v_alphabet, (b % 62) + 1, 1);
        exit when length(v_out) >= 10;
      end if;
    end loop;
  end loop;
  return v_out;
end $$;
revoke all on function public.sms_short_token() from public;

-- ---------- Link banana: ab chhota token ----------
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
  v_token := public.sms_short_token();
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

create or replace function public.create_salary_link(
  p_teacher uuid default null,
  p_staff uuid default null,
  p_days int default 180,
  p_label text default null,
  p_month text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_row public.parent_links;
begin
  if not public.is_super_admin() then
    raise exception 'Salary link sirf Admin bana sakta hai';
  end if;
  if (p_teacher is null) = (p_staff is null) then
    raise exception 'Teacher ya staff me se ek chuno';
  end if;
  v_token := public.sms_short_token();
  insert into public.parent_links
    (token_hash, teacher_id, staff_id, label, month,
     expires_at, created_by)
  values
    (encode(sha256(convert_to(v_token, 'utf8')), 'hex'),
     p_teacher, p_staff, p_label, p_month,
     now() + make_interval(days => greatest(coalesce(p_days, 180), 1)),
     auth.uid())
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'token', v_token,
    'expires_at', v_row.expires_at);
end $$;
revoke all on function public.create_salary_link(uuid, uuid, int, text, text) from public;
grant execute on function public.create_salary_link(uuid, uuid, int, text, text) to authenticated;

-- ---------- Parent view: chhota token + tithi-patrak ----------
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

-- ---------- Salary view: chhota token ----------
create or replace function public.employee_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_emp jsonb := null;
  v_month text;
  v_salary numeric := 0;
begin
  if p_token is null or length(p_token) < 8 then
    return jsonb_build_object('ok', false, 'error', 'Link sahi nahi hai');
  end if;
  select * into v_link from public.parent_links
   where token_hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex');
  if not found or (v_link.teacher_id is null and v_link.staff_id is null) then
    return jsonb_build_object('ok', false, 'error', 'Salary link nahi hai');
  end if;
  if v_link.revoked_at is not null then
    return jsonb_build_object('ok', false,
      'error', 'Ye link academy ne band kar diya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  if v_link.expires_at < now() then
    return jsonb_build_object('ok', false,
      'error', 'Ye link purana ho gaya hai. Naya link ke liye academy se sampark karein: 89594 83233');
  end if;
  v_month := coalesce(v_link.month,
    to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM'));
  v_salary := case when v_link.teacher_id is not null
    then coalesce((select monthly_salary from public.teacher_private
                    where teacher_id = v_link.teacher_id), 0)
    else coalesce((select monthly_salary from public.staff_private
                    where staff_id = v_link.staff_id), 0) end;

  select jsonb_build_object(
    'kind', case when v_link.teacher_id is not null then 'teacher' else 'staff' end,
    'name', coalesce(
      (select name from public.teachers where id = v_link.teacher_id),
      (select name from public.staff where id = v_link.staff_id)),
    'label', case when v_link.teacher_id is not null then 'Teaching Staff'
      else 'Non-Teaching Staff' || coalesce(
        ' · ' || nullif((select post from public.staff
                          where id = v_link.staff_id), ''), '') end,
    'monthly_salary', v_salary,
    'month', v_month,
    'month_paid', coalesce((select sum(amount) from public.staff_payments
        where type = 'salary' and month = v_month and deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0),
    'month_baki', greatest(v_salary + coalesce((
        select sum(coalesce(bonus,0) - coalesce(deduction,0)
                   - coalesce(absent_deduction,0)
                   - coalesce(advance_recovery,0) - amount)
        from public.staff_payments
        where type = 'salary' and month = v_month and deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0), 0),
    'advance_balance', greatest(coalesce((
        select sum(amount) from public.employee_advances
        where deleted_at is null
          and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and staff_id = v_link.staff_id))), 0)
      - coalesce((
        select sum(p.advance_recovery) from public.staff_payments p
        join public.employee_advances a on a.id = p.advance_id
        where p.type = 'salary' and p.deleted_at is null
          and ((v_link.teacher_id is not null and a.teacher_id = v_link.teacher_id)
            or (v_link.staff_id is not null and a.staff_id = v_link.staff_id))), 0), 0),
    'payments', coalesce((
        select jsonb_agg(jsonb_build_object(
            'month', f.month, 'type', f.type, 'amount', f.amount,
            'base_amount', f.base_amount, 'bonus', f.bonus,
            'deduction', f.deduction,
            'absent_deduction', f.absent_deduction,
            'advance_recovery', f.advance_recovery, 'heads', f.heads,
            'paid_on', f.paid_on, 'method', f.method,
            'receipt_no', f.receipt_no, 'note', f.note)
          order by f.paid_on desc, f.created_at desc)
        from (select * from public.staff_payments
               where deleted_at is null
                 and ((v_link.teacher_id is not null and teacher_id = v_link.teacher_id)
                   or (v_link.staff_id is not null and staff_id = v_link.staff_id))
               order by paid_on desc, created_at desc limit 24) f), '[]'::jsonb)
  ) into v_emp;

  return jsonb_build_object('ok', true, 'employee', v_emp,
    'expires_at', v_link.expires_at);
end $$;
revoke all on function public.employee_view(text) from public;
grant execute on function public.employee_view(text) to anon, authenticated;
