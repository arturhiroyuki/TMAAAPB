-- =====================================================================
-- Desafio de treinos EPM - estrutura do banco (Supabase)
-- Cole tudo no SQL Editor do Supabase e clique em "Run".
-- ANTES de rodar, troque o codigo da equipe na linha marcada com >>>.
-- =====================================================================

-- ---------- Tabelas ----------
create table if not exists public.members (
  id        uuid primary key references auth.users(id) on delete cascade,
  nick      text not null check (char_length(nick) between 1 and 30),
  joined_at timestamptz not null default now()
);

create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

-- Codigo da equipe: fica numa tabela que ninguem consegue ler pela API
create table if not exists public.settings_private (
  id        int primary key default 1 check (id = 1),
  team_code text not null
);

create table if not exists public.config (
  id           int primary key default 1 check (id = 1),
  p_m          int not null default 1 check (p_m between 0 and 50),   -- pontos por musculacao (ate a meta)
  cap          int not null default 3 check (cap between 1 and 7),    -- meta semanal de musculacoes
  p_t          int not null default 1 check (p_t between 0 and 50),   -- pontos por treino extra de TM
  bonus        int not null default 0 check (bonus between 0 and 50), -- bonus por bater a meta
  season_start date
);

create table if not exists public.posts (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references public.members(id) on delete cascade,
  type       text not null check (type in ('musc','tm')),
  train_date date not null,
  caption    text not null check (char_length(caption) between 2 and 280),
  photo_path text not null,
  created_at timestamptz not null default now(),
  -- 1 musculacao e 1 treino de TM por pessoa por dia
  unique (user_id, train_date, type)
);

create table if not exists public.kudos (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.members(id) on delete cascade,
  primary key (post_id, user_id)
);

insert into public.config (id) values (1) on conflict (id) do nothing;

-- >>> TROQUE 'TROQUE-ESTE-CODIGO' pelo codigo que voce vai passar para a equipe
insert into public.settings_private (id, team_code) values (1, 'TROQUE-ESTE-CODIGO')
on conflict (id) do nothing;

-- ---------- Funcoes auxiliares ----------
create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.members where id = auth.uid())
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid())
$$;

-- Entrar na equipe com o codigo (unica forma de virar membro)
create or replace function public.join_team(p_code text, p_nick text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'nao_logado'; end if;
  if char_length(trim(coalesce(p_nick,''))) < 1 then raise exception 'apelido_vazio'; end if;
  if not exists (select 1 from public.settings_private where id = 1 and team_code = p_code) then
    raise exception 'codigo_invalido';
  end if;
  insert into public.members (id, nick) values (auth.uid(), left(trim(p_nick), 30))
  on conflict (id) do update set nick = excluded.nick;
end $$;

-- Regras checadas no servidor a cada post
create or replace function public.posts_guard() returns trigger
language plpgsql set search_path = public as $$
declare hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  new.user_id := auth.uid();
  new.created_at := now();
  if new.train_date > hoje or new.train_date < hoje - 2 then
    raise exception 'data_invalida';
  end if;
  if new.photo_path not like auth.uid()::text || '/%' then
    raise exception 'foto_invalida';
  end if;
  return new;
end $$;

drop trigger if exists posts_guard on public.posts;
create trigger posts_guard before insert on public.posts
for each row execute function public.posts_guard();

-- ---------- Permissoes (Row Level Security) ----------
alter table public.members          enable row level security;
alter table public.admins           enable row level security;
alter table public.settings_private enable row level security;
alter table public.config           enable row level security;
alter table public.posts            enable row level security;
alter table public.kudos            enable row level security;

revoke all on public.members, public.admins, public.settings_private, public.config, public.posts, public.kudos from anon;
revoke all on public.settings_private from authenticated;
grant select on public.members, public.admins, public.config, public.posts, public.kudos to authenticated;
grant update (nick) on public.members to authenticated;
grant delete on public.members to authenticated;
grant update on public.config to authenticated;
grant insert, delete on public.posts, public.kudos to authenticated;
revoke all on function public.join_team(text, text) from public, anon;
grant execute on function public.join_team(text, text) to authenticated;

drop policy if exists "membros leem membros" on public.members;
create policy "membros leem membros" on public.members for select to authenticated using (public.is_member() or id = auth.uid());
drop policy if exists "membro edita o proprio apelido" on public.members;
create policy "membro edita o proprio apelido" on public.members for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
drop policy if exists "admin remove membro" on public.members;
create policy "admin remove membro" on public.members for delete to authenticated using (public.is_admin());

drop policy if exists "membros leem admins" on public.admins;
create policy "membros leem admins" on public.admins for select to authenticated using (public.is_member());

drop policy if exists "membros leem regras" on public.config;
create policy "membros leem regras" on public.config for select to authenticated using (public.is_member());
drop policy if exists "admin muda regras" on public.config;
create policy "admin muda regras" on public.config for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "membros leem posts" on public.posts;
create policy "membros leem posts" on public.posts for select to authenticated using (public.is_member());
drop policy if exists "membro publica" on public.posts;
create policy "membro publica" on public.posts for insert to authenticated with check (public.is_member() and user_id = auth.uid());
drop policy if exists "dono ou admin apaga post" on public.posts;
create policy "dono ou admin apaga post" on public.posts for delete to authenticated using (user_id = auth.uid() or public.is_admin());

drop policy if exists "membros leem kudos" on public.kudos;
create policy "membros leem kudos" on public.kudos for select to authenticated using (public.is_member());
drop policy if exists "membro da forca" on public.kudos;
create policy "membro da forca" on public.kudos for insert to authenticated with check (public.is_member() and user_id = auth.uid());
drop policy if exists "membro tira forca" on public.kudos;
create policy "membro tira forca" on public.kudos for delete to authenticated using (user_id = auth.uid());

-- ---------- Fotos (Storage) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 1048576, array['image/jpeg'])
on conflict (id) do nothing;

drop policy if exists "membros veem fotos" on storage.objects;
create policy "membros veem fotos" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and public.is_member());
drop policy if exists "membro envia foto na propria pasta" on storage.objects;
create policy "membro envia foto na propria pasta" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and public.is_member() and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "dono ou admin apaga foto" on storage.objects;
create policy "dono ou admin apaga foto" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ---------- Atualizacao ao vivo ----------
do $$
begin
  begin alter publication supabase_realtime add table public.posts;   exception when others then null; end;
  begin alter publication supabase_realtime add table public.members; exception when others then null; end;
  begin alter publication supabase_realtime add table public.kudos;   exception when others then null; end;
  begin alter publication supabase_realtime add table public.config;  exception when others then null; end;
end $$;

-- =====================================================================
-- DEPOIS de criar sua conta no site, rode SO a linha abaixo
-- (com o seu e-mail) para virar administrador:
--
-- insert into public.admins (user_id) select id from auth.users where email = 'SEU-EMAIL-AQUI';
--
-- Para trocar o codigo da equipe depois:
-- update public.settings_private set team_code = 'NOVO-CODIGO' where id = 1;
-- =====================================================================
