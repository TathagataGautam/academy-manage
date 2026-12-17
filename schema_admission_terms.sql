-- Tathagata PSC Academy — Admission Letter Terms & Conditions
-- (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (is_admin = Admin+Principal,
-- is_super_admin = sirf Admin). app_settings table pehle se ho to
-- ye script use dobara nahi banayegi — sirf admission_terms seed
-- karegi (pehle se ho to haath nahi lagayegi).
--
-- Admission letter me student ki mahine ki fees (batch fees - chhoot
-- = dena hai) ke saath ye terms numbered list me aayenge. Admin
-- Settings -> Admission Letter Terms se badal sakta hai, save rahenge.
-- Migration na chala ho to app tootta nahi — default terms se letter
-- banta rahega, sirf terms badalkar save nahi honge.

create table if not exists public.app_settings (
  key text primary key,
  value text,
  updated_at timestamptz not null default now()
);
alter table public.app_settings enable row level security;
drop policy if exists app_settings_select on public.app_settings;
drop policy if exists app_settings_super_insert on public.app_settings;
drop policy if exists app_settings_super_update on public.app_settings;
drop policy if exists app_settings_super_delete on public.app_settings;
create policy app_settings_select on public.app_settings for select to authenticated
  using (public.is_admin());
create policy app_settings_super_insert on public.app_settings for insert to authenticated
  with check (public.is_super_admin());
create policy app_settings_super_update on public.app_settings for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
create policy app_settings_super_delete on public.app_settings for delete to authenticated
  using (public.is_super_admin());

insert into public.app_settings (key, value) values ('admission_terms',
'Fees हर महीने की 7 तारीख़ तक जमा करनी होगी; उसके बाद ₹100 late fee लगेगा।
बीच महीने में admission हो या student बीच महीने में छोड़े, उस महीने की fees दिन के हिसाब से लगेगी — पूरे महीने की नहीं।
Student कुछ दिन न आए तो उन दिन की fees वापस नहीं होगी; लंबे समय के लिए बंद करना हो तो पहले academy में बताएँ, तभी band दिन की fees नहीं लगेगी।
Batch और class का समय academy तय करेगी; समय बदले तो पहले बता दिया जाएगा।
किताब, copy और अपना सामान student को साथ लाना होगा; academy का सामान खराब हो तो उसकी भरपाई करनी होगी।
Student का mobile number या पता बदले तो academy में तुरंत बताएँ, ताकि fees और ज़रूरी सूचना मिलती रहे।
Admission छोड़ना हो तो पहले academy में बताएँ और बाकी fees जमा करके जाएँ।')
on conflict (key) do nothing;

-- Anon (bina login) ke liye koi policy nahi = kuch nahi dikhega.
