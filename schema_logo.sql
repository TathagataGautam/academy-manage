-- Tathagata PSC Academy — Academy Logo: ek baar upload, hamesha wahi
-- (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (profiles, is_admin = Admin+Principal,
-- is_super_admin = sirf Admin, is_active_user; schema_staff_plus.sql ke
-- baad chalao, taaki app_settings ki policy sahi rahe).
--
-- Kaise kaam karta hai:
-- * Admin Settings -> Academy Logo me logo upload karta hai. Photo
--   browser me chhoti (max 400px, 60KB ke andar) hokar Storage ke
--   private 'photos' bucket me 'logo/...' path par jaati hai.
-- * Us path ko app_settings me key = 'academy_logo' par save kiya
--   jata hai — isiliye logo ek baar upload hokar hamesha wahi rehta
--   hai: header, login, ID card, letter, receipt, salary slip aur
--   unki image, sab me wahi logo lagta hai.
-- * Logo badalna/hatana bhi Settings se hi hota hai (sirf Admin).
--   Hatane par app me pehle se laga (embedded) logo fallback chalega.
-- * Is migration ki asal zaroorat: app_settings pehle sirf
--   Admin+Principal ko dikhta tha, isliye Teacher/Staff ke document
--   me upload wala logo nahi aata. Ab 'academy_logo' wali row har
--   active login wale ko dikhegi (baaki settings pehle jaisi band).
-- Migration na chala ho to app tootta nahi — Admin/Principal ko logo
-- dikhega, baaki ko embedded logo, aur Settings me notice aayega.

-- ---------- app_settings (na ho to banao) ----------
create table if not exists public.app_settings (
  key text primary key,
  value text,
  updated_at timestamptz not null default now()
);
alter table public.app_settings enable row level security;

-- Padhna: Admin+Principal sab settings; baaki active login wale sirf
-- academy_logo wali row (taaki unke document me bhi wahi logo lage).
drop policy if exists app_settings_select on public.app_settings;
create policy app_settings_select on public.app_settings for select to authenticated
  using (public.is_admin()
         or (key = 'academy_logo' and public.is_active_user()));

-- Logo lagana/badlana/hatana sirf Admin (settings card bhi sirf Admin ko
-- dikhta hai). Ye policy pehle se hain to waisi hi dobara ban jayengi.
drop policy if exists app_settings_super_insert on public.app_settings;
drop policy if exists app_settings_super_update on public.app_settings;
drop policy if exists app_settings_super_delete on public.app_settings;
create policy app_settings_super_insert on public.app_settings for insert to authenticated
  with check (public.is_super_admin());
create policy app_settings_super_update on public.app_settings for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy app_settings_super_delete on public.app_settings for delete to authenticated
  using (public.is_super_admin());

-- ---------- Storage bucket 'photos' (private) ----------
-- schema_signup_photo.sql se pehle se bana hai; na bana ho to yahin ban
-- jayega (200KB seema, sirf JPEG — logo 60KB ke andar compress hokar
-- aata hai). Bina login (anon) kuch nahi dikhega.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 204800, array['image/jpeg'])
on conflict (id) do nothing;

drop policy if exists photos_select on storage.objects;
create policy photos_select on storage.objects
  for select to authenticated
  using (bucket_id = 'photos' and public.is_active_user());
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
