-- Tathagata PSC Academy — Batch-wise Attendance Rights (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, batches, attendance,
-- teacher_attendance, staff_attendance, is_admin = Admin+Principal,
-- is_super_admin = sirf Admin, is_staff, is_active_user).
--
-- Faisla (plan 12.9):
-- * Student attendance ek hi page se, saare batch section-wise.
-- * Jis teacher/staff ko jis batch ka right hai, bas wahi batch use
--   dikhega aur wahi ki attendance woh dekh/bhar sakega (UI + RLS dono).
-- * Ek teacher ko kai (multiple) batch ka right mil sakta hai.
-- * Admin ko sab batch; Principal ko bhi sab student batch.
-- * Teacher/staff ki apni attendance (teaching + non-teaching) sirf
--   Admin aur Principal lagayenge — koi apni haaziri nahi badal sakega.
-- * Right Admin deta hai: app me Zyaada -> User / Rights me teacher ke
--   neeche batch tick karke Save.

-- ---------- Kis profile ko kaun-sa batch ----------
create table if not exists public.profile_batches (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  batch_id   uuid not null references public.batches(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_id, batch_id)
);
create index if not exists idx_profile_batches_batch
  on public.profile_batches(batch_id);

-- Purane teacher-batch link (batch_teachers) se right seed kar do,
-- taaki jis teacher ko jo batch pehle se diya tha woh bana rahe.
insert into public.profile_batches (profile_id, batch_id)
select t.profile_id, bt.batch_id
from public.batch_teachers bt
join public.teachers t on t.id = bt.teacher_id
where t.profile_id is not null and t.deleted_at is null
on conflict (profile_id, batch_id) do nothing;

-- ---------- Helper: is batch ka right hai kya ----------
-- Admin + Principal (is_admin) ko sab batch apne aap.
create or replace function public.has_batch_right(p_batch_id uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.profile_batches pb
    join public.profiles pr on pr.id = pb.profile_id
    where pb.profile_id = auth.uid()
      and pb.batch_id = p_batch_id
      and pr.active);
$$;

-- my_batch_ids ab profile_batches se (purani policies bhi sahi rahen)
create or replace function public.my_batch_ids() returns setof uuid
language sql security definer stable set search_path = public as $$
  select pb.batch_id from public.profile_batches pb
  join public.profiles pr on pr.id = pb.profile_id
  where pb.profile_id = auth.uid() and pr.active;
$$;

-- ---------- profile_batches RLS ----------
alter table public.profile_batches enable row level security;
-- Apne right khud dekho; Admin sabke dekhe. Right dena/badlana sirf Admin.
drop policy if exists profile_batches_select on public.profile_batches;
drop policy if exists profile_batches_super_insert on public.profile_batches;
drop policy if exists profile_batches_super_update on public.profile_batches;
drop policy if exists profile_batches_super_delete on public.profile_batches;
create policy profile_batches_select on public.profile_batches for select to authenticated
  using (profile_id = auth.uid() or public.is_super_admin());
create policy profile_batches_super_insert on public.profile_batches for insert to authenticated
  with check (public.is_super_admin());
create policy profile_batches_super_update on public.profile_batches for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy profile_batches_super_delete on public.profile_batches for delete to authenticated
  using (public.is_super_admin());

-- ---------- Student attendance: sirf apne batch ki ----------
drop policy if exists attendance_admin_all on public.attendance;
drop policy if exists attendance_teacher_select on public.attendance;
drop policy if exists attendance_teacher_insert on public.attendance;
drop policy if exists attendance_teacher_update on public.attendance;
drop policy if exists attendance_select on public.attendance;
drop policy if exists attendance_insert on public.attendance;
drop policy if exists attendance_update on public.attendance;
drop policy if exists attendance_principal_delete on public.attendance;
drop policy if exists attendance_super_delete on public.attendance;
create policy attendance_select on public.attendance for select to authenticated
  using (public.has_batch_right(batch_id));
create policy attendance_insert on public.attendance for insert to authenticated
  with check (public.has_batch_right(batch_id));
create policy attendance_update on public.attendance for update to authenticated
  using (public.has_batch_right(batch_id))
  with check (public.has_batch_right(batch_id));
create policy attendance_super_delete on public.attendance for delete to authenticated
  using (public.is_super_admin());

-- ---------- Student list: teacher sirf apne batch ke ----------
-- Admin/Principal sab; Staff (clerk/librarian) sab (library ke liye);
-- Teacher sirf tick kiye hue batch ke student.
drop policy if exists students_teacher_select on public.students;
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (public.is_active_user() and (
    public.is_admin() or public.is_staff()
    or batch_id in (select public.my_batch_ids())));

-- ---------- Teacher attendance: sirf Admin + Principal ----------
drop policy if exists teacher_attendance_admin_all on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_staff_update on public.teacher_attendance;
drop policy if exists teacher_attendance_select on public.teacher_attendance;
drop policy if exists teacher_attendance_insert on public.teacher_attendance;
drop policy if exists teacher_attendance_update on public.teacher_attendance;
drop policy if exists teacher_attendance_principal_delete on public.teacher_attendance;
drop policy if exists teacher_attendance_super_delete on public.teacher_attendance;
create policy teacher_attendance_select on public.teacher_attendance for select to authenticated
  using (public.is_admin());
create policy teacher_attendance_insert on public.teacher_attendance for insert to authenticated
  with check (public.is_admin());
create policy teacher_attendance_update on public.teacher_attendance for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy teacher_attendance_super_delete on public.teacher_attendance for delete to authenticated
  using (public.is_super_admin());

-- ---------- Non-teaching staff attendance: sirf Admin + Principal ----------
drop policy if exists staff_attendance_admin_all on public.staff_attendance;
drop policy if exists staff_attendance_staff_insert on public.staff_attendance;
drop policy if exists staff_attendance_staff_update on public.staff_attendance;
drop policy if exists staff_attendance_select on public.staff_attendance;
drop policy if exists staff_attendance_insert on public.staff_attendance;
drop policy if exists staff_attendance_update on public.staff_attendance;
drop policy if exists staff_attendance_principal_delete on public.staff_attendance;
drop policy if exists staff_attendance_super_delete on public.staff_attendance;
create policy staff_attendance_select on public.staff_attendance for select to authenticated
  using (public.is_admin());
create policy staff_attendance_insert on public.staff_attendance for insert to authenticated
  with check (public.is_admin());
create policy staff_attendance_update on public.staff_attendance for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy staff_attendance_super_delete on public.staff_attendance for delete to authenticated
  using (public.is_super_admin());

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
