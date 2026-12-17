-- Tathagata PSC Academy — Teacher/Staff Salary SMS + Salary Slip Link
-- 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (schema_sms_parent_link.sql:
-- parent_links + sms_queue; schema_staff_plus.sql: teacher_private,
-- employee_advances; staff_private, staff_payments, teachers, staff,
-- is_admin = Admin+Principal, is_super_admin = sirf Admin,
-- is_employee, has_right).
--
-- Design:
-- * Salary/advance add hote hi teacher/staff ko SIM se auto SMS:
--   naam, mahina, salary rakam, baki ho to baki, Details link,
--   Regards: तथागत PSC Academy. Link parent-link wala hi system hai
--   (token hash, expiry, Admin band/revoke kar sakta hai), bas link
--   teacher/staff se juda hota hai aur khulte hi sirf usi ki salary
--   slip dikhti hai — bonus/deduction/absent katauti/advance
--   recovery/heads ke saath. Dusre ki salary kabhi nahi dikhegi.
-- * Salary private hai: salary link banana sirf Admin; salary SMS
--   queue aur salary link Principal/Teacher/Staff ko dikhenge hi
--   nahi (RLS). Parent/library SMS pehle jaise hi chalenge.
-- Migration na chala ho to app tootta nahi — salary save ho jayegi,
-- sirf salary SMS nahi jayega; fees/admission SMS chalte rahenge.

-- ---------- Parent link: teacher/staff + mahina ----------
alter table public.parent_links
  add column if not exists teacher_id uuid
    references public.teachers(id) on delete cascade;
alter table public.parent_links
  add column if not exists staff_id uuid
    references public.staff(id) on delete cascade;
alter table public.parent_links add column if not exists month text;
alter table public.parent_links drop constraint if exists parent_links_check;
alter table public.parent_links drop constraint if exists parent_links_subject_check;
alter table public.parent_links add constraint parent_links_subject_check
  check (student_id is not null or library_member_id is not null
         or family_id is not null or teacher_id is not null
         or staff_id is not null);
alter table public.parent_links drop constraint if exists parent_links_month_check;
alter table public.parent_links add constraint parent_links_month_check
  check (month is null or month ~ '^[0-9]{4}-[0-9]{2}$');
create index if not exists idx_parent_links_teacher
  on public.parent_links(teacher_id) where teacher_id is not null;
create index if not exists idx_parent_links_staff
  on public.parent_links(staff_id) where staff_id is not null;

-- ---------- SMS queue: teacher/staff + salary kind ----------
alter table public.sms_queue
  add column if not exists teacher_id uuid
    references public.teachers(id) on delete set null;
alter table public.sms_queue
  add column if not exists staff_id uuid
    references public.staff(id) on delete set null;
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check
  check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder',
     'salary_paid','salary_partial','advance_paid'));

-- ---------- Salary link banana: sirf Admin ----------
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
  v_token := replace(gen_random_uuid()::text, '-', '');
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

-- ---------- Bina login salary slip: sirf token wale teacher/staff ki ----------
-- view_count parent_view() badhata hai (app dono bulata hai), isliye
-- yahan dobara nahi badhaya.
create or replace function public.employee_view(p_token text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_link public.parent_links;
  v_emp jsonb := null;
  v_month text;
  v_salary numeric := 0;
begin
  if p_token is null or length(p_token) < 16 then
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

-- ---------- RLS: salary link/SMS sirf Admin ko ----------
-- Parent/library link pehle jaise: Admin+Principal sab (salary wale
-- chhodkar), library manage wala sirf library member ke.
drop policy if exists parent_links_select on public.parent_links;
drop policy if exists parent_links_update on public.parent_links;
create policy parent_links_select on public.parent_links
  for select to authenticated
  using (public.is_super_admin()
         or (public.is_admin() and teacher_id is null and staff_id is null)
         or (library_member_id is not null
             and public.has_right('library_manage')));
create policy parent_links_update on public.parent_links
  for update to authenticated
  using (public.is_super_admin()
         or (public.is_admin() and teacher_id is null and staff_id is null)
         or (library_member_id is not null
             and public.has_right('library_manage')))
  with check (public.is_super_admin()
         or (public.is_admin() and teacher_id is null and staff_id is null)
         or (library_member_id is not null
             and public.has_right('library_manage')));

-- SMS queue: salary/advance SMS (message me salary rakam hai) sirf
-- Admin bana/dekh/sent-mark karega; baaki SMS pehle jaise employee.
drop policy if exists sms_queue_select on public.sms_queue;
drop policy if exists sms_queue_insert on public.sms_queue;
drop policy if exists sms_queue_update on public.sms_queue;
create policy sms_queue_select on public.sms_queue
  for select to authenticated
  using (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')));
create policy sms_queue_insert on public.sms_queue
  for insert to authenticated
  with check (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')));
create policy sms_queue_update on public.sms_queue
  for update to authenticated
  using (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')))
  with check (public.is_super_admin()
         or (public.is_employee()
             and kind not in ('salary_paid','salary_partial','advance_paid')));
-- Permanent delete pehle se sirf Admin hai (sms_queue_super_delete,
-- parent_links_super_delete) — waisa hi rakha hai.
