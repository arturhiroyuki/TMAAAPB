# Desafio de treinos EPM — manual do projeto

Leia este arquivo inteiro antes de mexer em qualquer coisa.

## Quem é o dono e como falar com ele

- **Artur**, gerente das equipes de tênis de mesa da Escola Paulista de Medicina (UNIFESP): masculina (**TMM**) e feminina (**TMF**).
- **Não sabe programar.** Responda sempre em **português**, explique em linguagem simples e dê passos exatos ("toque em…, cole…, clique em Run").
- Ele usa principalmente o **celular** (iPhone) e tem um MacBook.
- Ao terminar uma mudança, diga sempre: (1) o que mudou, (2) se precisa rodar SQL no Supabase, e qual arquivo, (3) em que ordem fazer as coisas.

## O que é o app

Um app web (PWA) onde os atletas registram treinos com foto e acompanham a competição interna.

- **Site:** https://arturhiroyuki.github.io (GitHub Pages, servindo o `index.html` da raiz deste repositório).
- **Backend:** Supabase, projeto `euznzwauarnutvizoexy` (https://euznzwauarnutvizoexy.supabase.co).
- **Chave pública** (pode ficar no código, já está no `index.html`): `sb_publishable_htoDNEKFVJAEim2hkLXVkg_uw2Iy1Jp`.
- **Nunca** coloque neste repositório: a chave secreta (`sb_secret_…`), o código da equipe, o token do extrato ou o e-mail do admin.

### Abas (barra inferior)

Placar · Feed · **+** (registrar treino) · Ranking · Perfil

- **Placar:** semana atual (seg–dom). Cada atleta mostra 3 "bolinhas" (musculações até a meta), "+N" para as que passam da meta e um contador de treinos extras de TM. Há filtro Todos/TMM/TMF, navegação entre semanas e uma faixa com a **turma campeã do mês anterior**.
- **Feed:** posts com foto inteira (sem corte), legenda, parceiros marcados, **reações com emoji** (🔥 💪 👏 😂 😮 ❤️, várias por pessoa) e **comentários**. Filtros: Todos, Musculação, Tênis de mesa, Meus (inclui posts em que a pessoa foi marcada). A foto e a foto de perfil ampliam ao tocar.
- **+ Registrar treino:** botões "Tirar foto agora" (câmera, `capture="environment"`) e "Escolher da galeria"; tipo Musculação ou Tênis de mesa; dia (hoje, ontem ou anteontem); legenda obrigatória. Em TM é possível **marcar parceiros, sem limite**. Os botões Cancelar/Publicar ficam fixos no rodapé.
- **Ranking:** modos **Atletas** e **Frequência por turma**; períodos Semanal, Mensal, Anual e Temporada, com setas para períodos anteriores; filtro TMM/TMF.
- **Perfil:** nome, turma, equipe, foto de perfil (trocar ou remover), **calendário pessoal** do mês, regras, sair. Para admins há também a área **Administração**: regras de pontuação, lista de turmas, "Copiar extrato da semana" e "Arquivar fotos antigas".

## Regras da competição (precisam bater entre app, extrato e texto do WhatsApp)

- **Meta base:** 3 musculações por semana (`config.cap = 3`). A semana vai de **segunda a domingo**, no horário de São Paulo.
- **Limite por dia:** no máximo **1 musculação e 1 treino de TM por pessoa por dia** (os dois no mesmo dia valem). Isso é garantido no banco por `unique(user_id, train_date, type)` e no cálculo por deduplicação (pessoa + dia + tipo), que vale também entre post próprio e marcação.
- **Pontos:** `min(musc, cap) * p_m + TM * p_t + (bonus se musc >= cap)`. Padrões: `p_m = 1`, `p_t = 1`, `bonus = 0`. Musculações além da meta ficam registradas, mas não pontuam.
- **Treino extra de TM** conta para o autor **e para cada pessoa marcada** (`posts.tagged`).
- **Frequência por turma** = soma de `min(musc, cap)` de cada atleta em cada semana ÷ (atletas × cap × semanas). Cada atleta só conta a partir da semana em que entrou (`members.joined_at`). Os treinos extras aparecem à parte.
- **Semana entre dois meses:** pertence ao mês e ao ano em que cai a **quinta-feira** dela (regra ISO). Isso vale para os rankings mensal e anual e para a frequência.
- **Turma campeã do mês:** a turma com maior frequência no mês anterior, considerando as duas equipes.
- **Registro atrasado:** até 2 dias depois (o banco recusa datas fora de hoje−2..hoje).
- **Fotos de posts com mais de 14 dias** são apagadas (o post e os pontos ficam). Isso acontece automaticamente, uma vez por dia, quando um admin abre o app, ou pelo botão na Administração.

## Arquitetura do código

- **Um único arquivo:** `index.html`, com o HTML, o CSS e o JS juntos. Não há etapa de build.
- Biblioteca: `@supabase/supabase-js@2.119.2` (UMD, via jsdelivr). Fontes: Barlow Condensed e Barlow (Google Fonts).
- Arquivos PWA na raiz: `manifest.webmanifest`, `icon-192.png`, `icon-512.png`, `icon-maskable-512.png` e `apple-touch-icon.png`.
- Visual: mesa de tênis de mesa. Azul `#1b56bd` como cor dominante, laranja `#ff6b1a` (a "bolinha") como destaque, fundo branco, com tema escuro via `light-dark()`.
- Layout de app no celular: `html,body{height:100%;overflow:hidden}`, com a grade `.app` dividida em cabeçalho, `main` (que rola) e barra inferior. Largura máxima de 640px.
- Login por e-mail e senha. O cadastro pede nome, turma, equipe, código da equipe e foto de perfil (opcional), e chama `join_team`.
- Dados: `loadData()` carrega posts, members, admins e config, depois `loadSocial()` (reações e comentários) e `loadAvatars()` (URLs assinadas).
- Atualização ao vivo: Supabase Realtime. Mudanças em `posts`, `members` e `config` chamam `loadData`; mudanças em `reactions` e `comments` chamam só `loadSocial`. Há também uma atualização a cada 90 s e ao voltar para o app.

### Lições já aprendidas (não regredir)

- **Feed sem piscar:** reagir, abrir o seletor de emojis ou abrir comentários atualiza só o bloco `[data-sx]` do post (`patchSoc`). Nunca redesenhe o feed inteiro por causa de reação ou comentário. As fotos já carregadas entram direto no HTML, a partir do cache `urls`.
- **Não redesenhar o feed com alguém digitando** um comentário (o código adia com `S.pend`).
- **Folhas e cartões com flex-column** precisam de `.card>*{flex-shrink:0}`. Sem isso, as caixas ficam espremidas no celular.
- Valores vindos do banco viram texto sempre por `esc()` ou `textContent`. Nunca monte HTML com dados sem escapar.
- **Limite de 1000 linhas do Supabase:** toda consulta que pode crescer (posts, reações, comentários) passa por `fetchAll()`, que busca em páginas de 1000. Nunca use só `.limit()`: o servidor corta em 1000 sem avisar.
- **Links assinados vencem** (6 h nos posts, 12 h nos perfis). `loadData()` limpa os caches `urls`/`avCache` a cada 5 h. Falha de rede ao pedir links não marca a foto como "indisponível".
- **iPhones com iOS antigo** (< 17.5) não entendem `light-dark()`: as cores claras ficam num `:root` simples e o tema escuro dentro de `@supports`.
- Fotos: os posts são comprimidos para JPEG de no máximo ~350 KB (lado maior até 1280px). A foto de perfil é recortada quadrada, com até 512px.

## Banco de dados (Supabase)

Tabelas em `public`, todas com RLS ligado:

| Tabela | Conteúdo |
|---|---|
| `members` | `id` (= auth.users), `nick`, `turma`, `equipe` ('TMM'/'TMF'), `avatar_path`, `joined_at`. Só entra via `join_team()` |
| `admins` | `user_id` dos administradores |
| `settings_private` | `team_code` e `report_token`. **Ninguém lê pela API** |
| `config` | `p_m`, `cap`, `p_t`, `bonus`, `season_start`, `turmas text[]`. Só admin altera |
| `posts` | `user_id`, `type` ('musc'/'tm'), `train_date`, `caption`, `photo_path` (null = foto arquivada), `tagged uuid[]`, `created_at`. `unique(user_id, train_date, type)` |
| `reactions` | `post_id`, `user_id`, `emoji` (lista fixa), PK nos três |
| `comments` | `post_id`, `user_id`, `body` (1–500), `created_at` |
| `kudos` | Antiga, não é mais usada (foi migrada para `reactions` com 🔥) |

**Funções**
- `is_member()`, `is_admin()`
- `join_team(code, nick, turma, equipe)`
- `archive_photos(ids)` (só admin)
- `untag_me(post)`
- `turmas_list()` (pública, usada na tela de cadastro)
- `ranking_report(token, from, to)`: usada pelo extrato automático. Pública, mas exige o token

**Gatilhos**
- `posts_guard`: força o autor e o horário, valida a data e a foto, limpa as marcações e permite marcar só em TM.
- `members_guard`: valida a turma contra `config.turmas` e confere que a foto de perfil está na pasta do próprio atleta.
- `comments_guard`: força o autor e o horário.

**Storage:** bucket privado `photos`. Cada atleta só envia arquivos para a pasta `<user_id>/`, e as fotos de perfil ficam em `<user_id>/avatar-<timestamp>.jpg`. Só membros veem. O dono ou um admin apaga.

**Autenticação:** a confirmação de e-mail está **desligada**, porque o SMTP padrão do Supabase não envia para fora do time do projeto. "Esqueci a senha" não funciona pelo app: o admin redefine em Authentication → Users.

**Histórico do SQL** (já rodado; está aqui só como registro):
1. `sql-01-estrutura-inicial.sql`
2. `sql-02-atualizacao-completa.sql`: fotos antigas, extrato, turmas, equipes e admin
3. `sql-03-marcacoes.sql`: parceiros em TM
4. `sql-04-social.sql`: foto de perfil, reações e comentários

Os valores privados foram trocados por marcadores nessas cópias.

## Como fazer mudanças

1. **Mudança só de tela ou lógica:** edite o `index.html` e faça o commit. O GitHub Pages publica em 1–2 minutos.
2. **Mudança no banco:** crie um arquivo novo `sql-NN-descricao.sql` que possa rodar de novo sem quebrar (`if not exists`, `create or replace`, `drop policy if exists`). Diga ao Artur para colar no **SQL Editor** e clicar em **Run** **antes** de publicar o `index.html` novo.
3. Teste no celular (largura de 375–390px) antes de entregar. Sem acesso ao Supabase real, dá para testar com um mock de `window.supabase`.
4. Se a mudança alterar regras, atualize **este arquivo**, a função `rulesText()` no app e o texto do extrato.

## Extrato semanal

Toda segunda às 9h07 (horário de São Paulo), uma tarefa agendada no claude.ai chama `ranking_report`, calcula o ranking da semana (geral, TMM e TMF), a frequência por turma, os parciais do mês e do ano e a turma campeã, e manda tudo ao Artur. O token **não** fica neste repositório. O botão "Copiar extrato da semana" na Administração é a alternativa manual.

## Ideias que o Artur ainda pode querer

- Aviso quando alguém comentar no seu post (precisa de notificação push)
- Semana justificada (prova ou lesão não conta na frequência)
- Sequência de semanas batendo a meta, com selo
- Validar ou invalidar post sem apagar
- Exportar planilha
