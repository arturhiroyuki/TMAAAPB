-- =====================================================================
-- Desafio de treinos EPM - ATUALIZACAO v5 (marcar parceiros no treino de TM)
-- Cole tudo no SQL Editor do Supabase e clique em "Run" (uma vez).
-- Nao apaga nada do que ja existe.
-- =====================================================================

-- 1) Cada post de tenis de mesa guarda a lista de parceiros marcados (sem limite)
alter table public.posts add column if not exists tagged uuid[] not null default '{}';

-- 2) Regras checadas no servidor a cada post (agora tambem limpa as marcacoes)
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
  -- so treino de tenis de mesa pode marcar parceiros; so vale marcar atletas da equipe; o proprio autor sai da lista
  if new.type = 'tm' then
    new.tagged := coalesce((select array_agg(distinct m.id) from public.members m
                            where m.id = any (coalesce(new.tagged, '{}')) and m.id <> auth.uid()), '{}');
  else
    new.tagged := '{}';
  end if;
  return new;
end $$;

-- 3) Quem foi marcado pode tirar a propria marcacao
create or replace function public.untag_me(p_post uuid) returns void
language sql security definer set search_path = public as $$
  update public.posts set tagged = array_remove(tagged, auth.uid())
   where id = p_post and auth.uid() = any (tagged);
$$;
revoke all on function public.untag_me(uuid) from public, anon;
grant execute on function public.untag_me(uuid) to authenticated;

-- 4) Extrato automatico passa a incluir os marcados de cada treino
create or replace function public.ranking_report(p_token text, p_from date, p_to date) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if p_token is null or not exists (select 1 from public.settings_private where id = 1 and report_token = p_token) then
    raise exception 'token_invalido';
  end if;
  return json_build_object(
    'config',  (select row_to_json(c) from (select p_m, cap, p_t, bonus, season_start, turmas from public.config where id = 1) c),
    'members', (select coalesce(json_agg(json_build_object('id', id, 'nick', nick, 'turma', turma, 'equipe', equipe, 'joined', joined_at)), '[]'::json) from public.members),
    'posts',   (select coalesce(json_agg(json_build_object('u', user_id, 'd', train_date, 't', type, 'g', tagged) order by train_date), '[]'::json)
                  from public.posts where train_date between p_from and p_to)
  );
end $$;
revoke all on function public.ranking_report(text, date, date) from public;
grant execute on function public.ranking_report(text, date, date) to anon, authenticated;
