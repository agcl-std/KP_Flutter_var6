-- Таблиці: data — JSON моделі, owner — uid користувача (Firebase Auth).
create table public.disciplines (id text primary key, owner text not null, data jsonb not null);
create table public.materials   (id text primary key, owner text not null, data jsonb not null);

alter table public.disciplines enable row level security;
alter table public.materials   enable row level security;
grant all on public.disciplines, public.materials to anon, authenticated;

-- shortcut: автентифікація йде через Firebase, тож JWT Supabase не містить uid;
-- політика лише вимагає owner, а фільтр за owner виконує клієнт. Для строгої ізоляції — Supabase Auth.
create policy "disciplines_rw" on public.disciplines for all to anon, authenticated
  using (owner is not null) with check (owner is not null);
create policy "materials_rw" on public.materials for all to anon, authenticated
  using (owner is not null) with check (owner is not null);

-- Bucket для вкладень (до 20 МБ) і політика доступу до його об'єктів.
insert into storage.buckets (id, name, public, file_size_limit)
values ('attachments', 'attachments', true, 20971520);
create policy "attachments_rw" on storage.objects for all to anon, authenticated
  using (bucket_id = 'attachments') with check (bucket_id = 'attachments');

-- Realtime: потоки змін для списків.
alter publication supabase_realtime add table public.disciplines, public.materials;
