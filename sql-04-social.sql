-- =====================================================================
-- Desafio de treinos EPM - ATUALIZACAO v6 (foto de perfil, comentarios e reacoes)
-- Cole tudo no SQL Editor do Supabase e clique em "Run" (uma vez).
-- Nao apaga nada: os foguinhos que ja existem viram reacoes 🔥.
-- =====================================================================

-- 1) Foto de perfil: guardada na mesma pasta de fotos, dentro da pasta do proprio atleta
alter table public.members add column if not exists avatar_path text;
revoke update on public.members from authenticated;
grant update (nick, turma, equipe, avatar_path) on public.members to authenticated;

create or replace function public.members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.turma is not null and not (new.turma = any (coalesce((select turmas from public.config where id = 1), '{}'))) then
    raise exception 'turma_invalida';
  end if;
  if new.avatar_path is not null and new.avatar_path not like new.id::text || '/%' then
    raise exception 'foto_invalida';
  end if;
  return new;
end $$;
drop trigger if exists members_guard on public.members;
create trigger members_guard before insert or update of turma, avatar_path on public.members
for each row execute function public.members_guard();

-- 2) Comentarios nos posts
create table if not exists public.comments (
  id         uuid primary key default gen_random_uuid(),
  post_id    uuid not null references public.posts(id) on delete cascade,
  user_id    uuid not null default auth.uid() references public.members(id) on delete cascade,
  body       text not null check (char_length(trim(body)) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists comments_post_idx on public.comments (post_id);

create or replace function public.comments_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  new.user_id := auth.uid();
  new.created_at := now();
  new.body := trim(new.body);
  return new;
end $$;
drop trigger if exists comments_guard on public.comments;
create trigger comments_guard before insert on public.comments
for each row execute function public.comments_guard();

alter table public.comments enable row level security;
revoke all on public.comments from anon;
grant select, insert, delete on public.comments to authenticated;
drop policy if exists "membros leem comentarios" on public.comments;
create policy "membros leem comentarios" on public.comments for select to authenticated using (public.is_member());
drop policy if exists "membro comenta" on public.comments;
create policy "membro comenta" on public.comments for insert to authenticated with check (public.is_member() and user_id = auth.uid());
drop policy if exists "dono ou admin apaga comentario" on public.comments;
create policy "dono ou admin apaga comentario" on public.comments for delete to authenticated using (user_id = auth.uid() or public.is_admin());

-- 3) Reacoes com emoji (cada pessoa pode usar varios emojis diferentes no mesmo post)
create table if not exists public.reactions (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.members(id) on delete cascade,
  emoji   text not null check (emoji in ('🔥','💪','👏','😂','😮','❤️')),
  primary key (post_id, user_id, emoji)
);
alter table public.reactions enable row level security;
revoke all on public.reactions from anon;
grant select, insert, delete on public.reactions to authenticated;
drop policy if exists "membros leem reacoes" on public.reactions;
create policy "membros leem reacoes" on public.reactions for select to authenticated using (public.is_member());
drop policy if exists "membro reage" on public.reactions;
create policy "membro reage" on public.reactions for insert to authenticated with check (public.is_member() and user_id = auth.uid());
drop policy if exists "membro tira reacao" on public.reactions;
create policy "membro tira reacao" on public.reactions for delete to authenticated using (user_id = auth.uid());

-- 4) Os foguinhos antigos viram reacoes 🔥
insert into public.reactions (post_id, user_id, emoji)
select post_id, user_id, '🔥' from public.kudos
on conflict do nothing;

-- 5) Atualizacao ao vivo
do $$
begin
  begin alter publication supabase_realtime add table public.comments;  exception when others then null; end;
  begin alter publication supabase_realtime add table public.reactions; exception when others then null; end;
end $$;
