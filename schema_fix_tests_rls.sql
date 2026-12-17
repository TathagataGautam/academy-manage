-- Fix: tests <-> test_marks RLS infinite recursion (17 Dec 2026)
-- Portal migration me tests_select policy test_marks ko aur
-- test_marks_select policy tests ko refer karti thi — dono query
-- par "infinite recursion detected in policy" error aata tha,
-- isliye app Test band samajh raha tha jabki table maujood the.
-- Security-definer helper se recursion tootta hai.
create or replace function public.test_batch_of(p_test uuid)
returns uuid language sql security definer stable set search_path = public as $$
  select batch_id from public.tests where id = p_test;
$$;
create or replace function public.my_mark_in_test(p_test uuid)
returns boolean language sql security definer stable set search_path = public as $$
  select exists (select 1 from public.test_marks m
                 where m.test_id = p_test
                   and m.student_id in (select public.my_student_ids()));
$$;
drop policy if exists tests_select on public.tests;
create policy tests_select on public.tests for select to authenticated
  using (public.is_active_user() and (
    public.can_manage_batch(batch_id) or public.my_mark_in_test(id)));
drop policy if exists test_marks_select on public.test_marks;
create policy test_marks_select on public.test_marks for select to authenticated
  using (public.is_active_user() and (
    student_id in (select public.my_student_ids())
    or public.can_manage_batch(public.test_batch_of(test_id))));
drop policy if exists test_marks_insert on public.test_marks;
create policy test_marks_insert on public.test_marks for insert to authenticated
  with check (public.is_active_user()
              and public.can_manage_batch(public.test_batch_of(test_id)));
drop policy if exists test_marks_update on public.test_marks;
create policy test_marks_update on public.test_marks for update to authenticated
  using (public.is_active_user()
         and public.can_manage_batch(public.test_batch_of(test_id)))
  with check (public.is_active_user()
              and public.can_manage_batch(public.test_batch_of(test_id)));
