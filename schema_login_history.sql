-- Kisne kab pravesh kiya (17 Dec 2026)
-- Har login par ek panti; soochi sirf Admin ko dikhti hai.
create table if not exists public.login_history (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid references public.profiles(id) on delete set null,
  name text,
  email text,
  role text,
  device text,
  created_at timestamptz not null default now()
);
create index if not exists idx_login_history_created
  on public.login_history (created_at desc);
alter table public.login_history enable row level security;
drop policy if exists login_history_insert on public.login_history;
create policy login_history_insert on public.login_history
  for insert to authenticated
  with check (profile_id = auth.uid());
drop policy if exists login_history_select on public.login_history;
create policy login_history_select on public.login_history
  for select to authenticated
  using (public.is_super_admin());
drop policy if exists login_history_update on public.login_history;
create policy login_history_update on public.login_history
  for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
drop policy if exists login_history_delete on public.login_history;
create policy login_history_delete on public.login_history
  for delete to authenticated
  using (public.is_super_admin());
