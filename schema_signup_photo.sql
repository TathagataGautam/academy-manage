-- Tathagata PSC Academy — Teacher/Staff password khud banaye, par entry
-- Admin ki + Photo (student/teacher/staff) — 16 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, students, teachers, staff,
-- is_admin = Admin+Principal, is_super_admin = sirf Admin, is_active_user).
--
-- Flow (Admin ke add karne ka hi matlab hai, password teacher ka apna):
-- 1. Admin pehle teacher/staff add karta hai email ke saath — wahi asal
--    entry hai, batch bhi Admin hi deta hai.
-- 2. Teacher login screen par USI email se account/password banata hai.
--    System email match karke use usi teacher record se jod deta hai,
--    profile Active ho jata hai aur Admin ke diye batch ke attendance
--    rights (profile_batches) apne aap mil jate hain.
-- 3. Jis email ko Admin ne add nahi kiya, uska account bane bhi to koi
--    access nahi — profile Pending (inactive) rehta hai, login par
--    "Admin ne aapko add nahi kiya hai" dikhta hai, aur User / Rights ki
--    pending list me dikhta hai. Admin chahe to use teacher/staff me add
--    karke jod de (tab login chalu), ya hata de (rejected).
-- * students/teachers/staff.photo_url — storage path rehta hai.
-- * Storage bucket 'photos' (private): login wale photo dekh sakte hain
--   (signed URL), upload/badlav sirf Admin+Principal.
-- Migration na chala ho to app tootta nahi — photo par saaf notice
-- aayega, par signup-jodne ke liye ye Run karna zaroori hai.

-- ---------- Profiles: email + approved + rejected ----------
alter table public.profiles add column if not exists email text;
alter table public.profiles
  add column if not exists approved boolean not null default true;
alter table public.profiles
  add column if not exists rejected boolean not null default false;

-- Purane profiles me email auth se bhar do
update public.profiles p
   set email = u.email
  from auth.users u
 where u.id = p.id and (p.email is null or p.email = '');

-- ---------- Email match karke jodna (asli kaam yahin hai) ----------
-- Diye hue auth user ko Admin ke add kiye teacher/staff record se email
-- match par jodo. Match mile to profile Active+approved, record par
-- profile_id, aur teacher ke batch rights profile_batches me.
-- Lautata hai: 'matched' | 'pending' | 'rejected'
create or replace function public.link_signup_profile(p_user uuid, p_email text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_teacher public.teachers%rowtype;
  v_staff   public.staff%rowtype;
  v_rejected boolean;
begin
  select rejected into v_rejected from public.profiles where id = p_user;
  if coalesce(v_rejected, false) then
    return 'rejected';
  end if;

  -- Admin ne teacher add kiya hai is email se?
  select * into v_teacher from public.teachers
   where lower(coalesce(email, '')) = lower(p_email)
     and active and deleted_at is null
     and (profile_id is null or profile_id = p_user)
   order by created_at limit 1;
  if found then
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (p_user, v_teacher.name, p_email, 'teacher', true, true, false)
    on conflict (id) do update
      set name = excluded.name, email = excluded.email, role = 'teacher',
          active = true, approved = true, rejected = false;
    update public.teachers set profile_id = p_user where id = v_teacher.id;
    -- Admin ke diye batch = attendance rights
    if to_regclass('public.profile_batches') is not null
       and to_regclass('public.batch_teachers') is not null then
      insert into public.profile_batches (profile_id, batch_id)
      select p_user, batch_id from public.batch_teachers
       where teacher_id = v_teacher.id
      on conflict do nothing;
    end if;
    return 'matched';
  end if;

  -- Admin ne staff add kiya hai is email se?
  select * into v_staff from public.staff
   where lower(coalesce(email, '')) = lower(p_email)
     and active and deleted_at is null
     and (profile_id is null or profile_id = p_user)
   order by created_at limit 1;
  if found then
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (p_user, v_staff.name, p_email, 'staff', true, true, false)
    on conflict (id) do update
      set name = excluded.name, email = excluded.email, role = 'staff',
          active = true, approved = true, rejected = false;
    update public.staff set profile_id = p_user where id = v_staff.id;
    return 'matched';
  end if;

  return 'pending';
end $$;

-- Login par app ye bulata hai: Admin ne baad me add kiya ho to bhi
-- email match hote hi jud jaye, dobara signup na karna pade.
create or replace function public.claim_signup()
returns text
language plpgsql security definer set search_path = public as $$
declare
  v_email text;
  v_name text;
  v_role text;
  v_result text;
begin
  if auth.uid() is null then
    return 'pending';
  end if;
  select email,
         nullif(trim(coalesce(raw_user_meta_data ->> 'name', '')), ''),
         coalesce(raw_user_meta_data ->> 'desired_role', 'teacher')
    into v_email, v_name, v_role
    from auth.users where id = auth.uid();
  if v_role not in ('teacher', 'staff') then
    v_role := 'teacher';
  end if;
  v_result := public.link_signup_profile(auth.uid(), v_email);
  if v_result = 'pending' then
    -- Admin ne add nahi kiya: pending profile banao/taaza rakho,
    -- taaki User / Rights ki pending list me dikhe. Access kuch nahi.
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (auth.uid(), coalesce(v_name, v_email), v_email, v_role, false, false, false)
    on conflict (id) do update
      set email = excluded.email
      where public.profiles.approved = false
        and public.profiles.rejected = false;
  end if;
  return v_result;
end $$;

revoke all on function public.link_signup_profile(uuid, text) from public, anon, authenticated;
grant execute on function public.claim_signup() to authenticated;

-- ---------- Signup trigger: account bante hi match karke jodo ----------
create or replace function public.handle_new_signup() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_role text := coalesce(new.raw_user_meta_data ->> 'desired_role', 'teacher');
  v_name text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'name', '')), '');
begin
  if public.link_signup_profile(new.id, new.email) = 'pending' then
    if v_role not in ('teacher', 'staff') then
      v_role := 'teacher';
    end if;
    insert into public.profiles (id, name, email, role, active, approved, rejected)
    values (new.id, coalesce(v_name, new.email), new.email, v_role, false, false, false)
    on conflict (id) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists trg_handle_new_signup on auth.users;
create trigger trg_handle_new_signup
  after insert on auth.users
  for each row execute function public.handle_new_signup();

-- Backup policy: trigger se profile na bana ho to login par user khud
-- sirf apna PENDING profile bana sake — role teacher/staff, active false,
-- approved false, rejected false. Apne ko Active/Admin karna mumkin nahi.
drop policy if exists profiles_self_signup_insert on public.profiles;
create policy profiles_self_signup_insert on public.profiles
  for insert to authenticated
  with check (id = auth.uid()
              and role in ('teacher', 'staff')
              and active = false
              and approved = false
              and rejected = false);

-- ---------- Photo column ----------
alter table public.students add column if not exists photo_url text;
alter table public.teachers add column if not exists photo_url text;
alter table public.staff    add column if not exists photo_url text;

-- ---------- Storage bucket 'photos' (private) ----------
-- Photo browser me 20-30KB tak compress hokar aati hai; bucket par bhi
-- 200KB ki seema aur sirf JPEG rakhi hai, taaki galti se badi file na jaye.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 204800, array['image/jpeg'])
on conflict (id) do update
  set public = false,
      file_size_limit = 204800,
      allowed_mime_types = array['image/jpeg'];

-- Login wale (active profile) photo dekh sakte hain — app signed URL
-- banata hai. Bina login (anon) kuch nahi dikhega.
drop policy if exists photos_select on storage.objects;
create policy photos_select on storage.objects
  for select to authenticated
  using (bucket_id = 'photos' and public.is_active_user());

-- Upload / badlav / hatana sirf Admin + Principal
drop policy if exists photos_insert on storage.objects;
create policy photos_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos' and public.is_admin());

drop policy if exists photos_update on storage.objects;
create policy photos_update on storage.objects
  for update to authenticated
  using (bucket_id = 'photos' and public.is_admin())
  with check (bucket_id = 'photos' and public.is_admin());

drop policy if exists photos_delete on storage.objects;
create policy photos_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'photos' and public.is_admin());
