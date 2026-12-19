-- =====================================================================
-- Desafio de treinos EPM - ATUALIZACAO COMPLETA (v2 + v3 + v4)
-- Cole TUDO no SQL Editor do Supabase e clique em "Run" uma vez.
-- Nao apaga nada do que ja existe. Pode rodar de novo sem problema.
-- =====================================================================

-- ===== PARTE A: fotos antigas e extrato automatico =====
-- A1) Posts antigos podem ficar sem foto (a foto e apagada, o treino e os pontos ficam)
alter table public.posts alter column photo_path drop not null;

-- A2) A regra de seguranca dos posts continua exigindo foto no momento de publicar
create or replace function public.posts_guard() returns trigger
language plpgsql set search_path = public as $$
declare hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  new.user_id := auth.uid();
  new.created_at := now();
  if new.train_date > hoje or new.train_date < hoje - 2 then
    raise exception 'data_invalida';
  end if;
  if new.photo_path is null or new.photo_path not like auth.uid()::text || '/%' then
    raise exception 'foto_invalida';
  end if;
  return new;
end $$;

-- A3) Arquivar fotos com mais de 14 dias (so administradores; o site chama isso sozinho)
create or replace function public.archive_photos(p_ids uuid[]) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'sem_permissao'; end if;
  update public.posts set photo_path = null
   where id = any(p_ids) and photo_path is not null
     and train_date < (now() at time zone 'America/Sao_Paulo')::date - 14;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.archive_photos(uuid[]) from public, anon;
grant execute on function public.archive_photos(uuid[]) to authenticated;

-- A4) Extrato automatico: entrega so apelidos, datas e tipos de treino (sem fotos, legendas ou e-mails)
alter table public.settings_private add column if not exists report_token text;
update public.settings_private set report_token = 'TOKEN-DO-EXTRATO-FORA-DO-REPOSITORIO' where id = 1;

create or replace function public.ranking_report(p_token text, p_from date, p_to date) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if p_token is null or not exists (select 1 from public.settings_private where id = 1 and report_token = p_token) then
    raise exception 'token_invalido';
  end if;
  return json_build_object(
    'config',  (select row_to_json(c) from (select p_m, cap, p_t, bonus, season_start from public.config where id = 1) c),
    'members', (select coalesce(json_agg(json_build_object('id', id, 'nick', nick)), '[]'::json) from public.members),
    'posts',   (select coalesce(json_agg(json_build_object('u', user_id, 'd', train_date, 't', type) order by train_date), '[]'::json)
                  from public.posts where train_date between p_from and p_to)
  );
end $$;
revoke all on function public.ranking_report(text, date, date) from public;
grant execute on function public.ranking_report(text, date, date) to anon, authenticated;

-- ===== PARTE B: turmas e frequencia =====
-- B1) Lista de turmas (o administrador pode editar pelo app, em Perfil > Administracao)
alter table public.config add column if not exists turmas text[] not null
  default array['87','88','89','90','91','92','93','94','95','Outro'];

-- B2) Meta base: 3 musculacoes por semana
update public.config set cap = 3 where id = 1;

-- B3) Cada atleta guarda a sua turma
alter table public.members add column if not exists turma text;
revoke update on public.members from authenticated;
grant update (nick, turma) on public.members to authenticated;

create or replace function public.members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.turma is not null and not (new.turma = any (coalesce((select turmas from public.config where id = 1), '{}'))) then
    raise exception 'turma_invalida';
  end if;
  return new;
end $$;
drop trigger if exists members_guard on public.members;
create trigger members_guard before insert or update of turma on public.members
for each row execute function public.members_guard();

-- B4) Lista de turmas visivel na tela de cadastro (antes de entrar na equipe)
create or replace function public.turmas_list() returns text[]
language sql stable security definer set search_path = public as $$
  select turmas from public.config where id = 1
$$;
grant execute on function public.turmas_list() to anon, authenticated;

-- ===== PARTE C: equipes TMM/TMF, entrada na equipe e administrador =====

-- C1) Equipe de cada atleta: TMM (masculina) ou TMF (feminina)
alter table public.members add column if not exists equipe text;
alter table public.members drop constraint if exists members_equipe_check;
alter table public.members add constraint members_equipe_check check (equipe is null or equipe in ('TMM','TMF'));
revoke update on public.members from authenticated;
grant update (nick, turma, equipe) on public.members to authenticated;

-- C2) Entrar na equipe recebe nome, turma e equipe
drop function if exists public.join_team(text, text);
drop function if exists public.join_team(text, text, text);
create or replace function public.join_team(p_code text, p_nick text, p_turma text, p_equipe text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'nao_logado'; end if;
  if char_length(trim(coalesce(p_nick,''))) < 1 then raise exception 'apelido_vazio'; end if;
  if not exists (select 1 from public.settings_private where id = 1 and team_code = p_code) then
    raise exception 'codigo_invalido';
  end if;
  insert into public.members (id, nick, turma, equipe)
  values (auth.uid(), left(trim(p_nick), 30), nullif(p_turma, ''), nullif(p_equipe, ''))
  on conflict (id) do update set nick = excluded.nick,
    turma = coalesce(excluded.turma, public.members.turma),
    equipe = coalesce(excluded.equipe, public.members.equipe);
end $$;
revoke all on function public.join_team(text, text, text, text) from public, anon;
grant execute on function public.join_team(text, text, text, text) to authenticated;

-- C3) Extrato automatico com turma, equipe e data de entrada
create or replace function public.ranking_report(p_token text, p_from date, p_to date) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if p_token is null or not exists (select 1 from public.settings_private where id = 1 and report_token = p_token) then
    raise exception 'token_invalido';
  end if;
  return json_build_object(
    'config',  (select row_to_json(c) from (select p_m, cap, p_t, bonus, season_start, turmas from public.config where id = 1) c),
    'members', (select coalesce(json_agg(json_build_object('id', id, 'nick', nick, 'turma', turma, 'equipe', equipe, 'joined', joined_at)), '[]'::json) from public.members),
    'posts',   (select coalesce(json_agg(json_build_object('u', user_id, 'd', train_date, 't', type) order by train_date), '[]'::json)
                  from public.posts where train_date between p_from and p_to)
  );
end $$;
revoke all on function public.ranking_report(text, date, date) from public;
grant execute on function public.ranking_report(text, date, date) to anon, authenticated;

-- C4) Artur como administrador
insert into public.admins (user_id)
select id from auth.users where lower(email) = 'EMAIL-DO-ADMIN'
on conflict (user_id) do nothing;

-- Conferencia: deve mostrar 1 linha com o seu e-mail
select u.email, 'administrador' as papel from public.admins a join auth.users u on u.id = a.user_id;
