-- =====================================================================
-- Painel Creator da Beatriz: instalação do banco (1 de 3)
--
-- Antes de rodar:
--   1. Em Authentication > Users, a Beatriz já tem o login dela.
--   2. Troque TROQUE_PELO_UID_DA_CLIENTE pelo UID dela em todo o arquivo (Localizar e substituir).
--      O UID fica em Authentication > Users > clique no usuário > "User UID".
--   3. Em Authentication > Sign In / Providers, desligue "Allow new users to sign up".
-- Depois: SQL Editor > cole o arquivo inteiro > Run.
-- Se algo falhar, nada é gravado. Se o banco já tiver um painel, ele para sem mexer.
-- Ordem: 1-setup-cliente.sql, 2-avisos-push.sql, seed-beatriz.sql e o arquivo de chaves (privado).
-- =====================================================================

begin;

do $$
begin
  if 'TROQUE_PELO_UID_DA_CLIENTE' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'Troque TROQUE_PELO_UID_DA_CLIENTE pelo UID da cliente (Authentication > Users) antes de rodar. Nada foi alterado.';
  end if;
  if not exists (select 1 from auth.users where id = 'TROQUE_PELO_UID_DA_CLIENTE'::uuid) then
    raise exception 'Esse UID não existe em Authentication > Users deste projeto. Nada foi alterado.';
  end if;
  if to_regclass('public.painel_tarefas') is not null or to_regclass('public.ugc_trabalhos') is not null then
    raise exception 'Este banco já tem um painel instalado. Nada foi alterado.';
  end if;
end $$;

-- ---------- Quem é a dona do painel ----------
create or replace function public.is_owner() returns boolean language sql stable as $$ select auth.uid() = 'TROQUE_PELO_UID_DA_CLIENTE'::uuid $$;
revoke all on function public.is_owner() from public;
grant execute on function public.is_owner() to anon, authenticated, service_role;

-- ---------- Portfólio (site): conteúdo, visitas e mensagens ----------
-- O site lê pela função portfolio-publico e grava pela função track (as duas com a chave de serviço).
create table if not exists public.portfolio_itens (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('video', 'feedback', 'marca', 'nicho', 'texto', 'foto', 'contato', 'servico', 'data')),
  titulo text not null,
  titulo_en text,
  youtube_id text,
  categoria text,
  texto_pt text,
  texto_en text,
  logo_url text,
  data_mes int,
  data_dia int,
  ordem int default 0,
  ativo boolean default true,
  created_at timestamptz default now()
);
create index if not exists portfolio_itens_tipo_ordem_idx on public.portfolio_itens (tipo, ordem);

create table if not exists public.portfolio_events (
  id uuid primary key default gen_random_uuid(),
  event_type text not null check (event_type in ('page_view', 'button_click', 'video_view', 'video_retention')),
  event_name text,
  session_id text,
  page_path text,
  metadata jsonb,
  created_at timestamptz default now()
);
create index if not exists portfolio_events_created_at_idx on public.portfolio_events (created_at desc);

create table if not exists public.portfolio_leads (
  id uuid primary key default gen_random_uuid(),
  name text,
  email text,
  phone text,
  brand text,
  budget text,
  message text,
  source text,
  created_at timestamptz default now()
);
create index if not exists portfolio_leads_created_at_idx on public.portfolio_leads (created_at desc);

alter table public.portfolio_itens enable row level security;
alter table public.portfolio_events enable row level security;
alter table public.portfolio_leads enable row level security;
revoke all on public.portfolio_itens, public.portfolio_events, public.portfolio_leads from anon;

drop policy if exists "Painel: leitura do portfólio" on public.portfolio_itens;
drop policy if exists "Painel: criação no portfólio" on public.portfolio_itens;
drop policy if exists "Painel: atualização do portfólio" on public.portfolio_itens;
drop policy if exists "Painel: exclusão no portfólio" on public.portfolio_itens;
create policy "Painel: leitura do portfólio" on public.portfolio_itens for select to authenticated using (public.is_owner());
create policy "Painel: criação no portfólio" on public.portfolio_itens for insert to authenticated with check (public.is_owner());
create policy "Painel: atualização do portfólio" on public.portfolio_itens for update to authenticated using (public.is_owner()) with check (public.is_owner());
create policy "Painel: exclusão no portfólio" on public.portfolio_itens for delete to authenticated using (public.is_owner());

drop policy if exists "Painel: leitura de visitas" on public.portfolio_events;
create policy "Painel: leitura de visitas" on public.portfolio_events for select to authenticated using (public.is_owner());

drop policy if exists "Painel: leitura de mensagens" on public.portfolio_leads;
drop policy if exists "Painel: exclusão de mensagens" on public.portfolio_leads;
create policy "Painel: leitura de mensagens" on public.portfolio_leads for select to authenticated using (public.is_owner());
create policy "Painel: exclusão de mensagens" on public.portfolio_leads for delete to authenticated using (public.is_owner());

grant select, insert, update, delete on public.portfolio_itens to authenticated;
grant select on public.portfolio_itens to service_role;
grant select on public.portfolio_events to authenticated;
grant select, delete on public.portfolio_leads to authenticated;
grant insert on public.portfolio_events, public.portfolio_leads to service_role;

-- ---------- Painel Creator ----------
-- ---------- Tabelas ----------
create table public.cofre_config (
  "id" integer default 1 not null,
  "created_at" timestamp with time zone default now() not null,
  "salt" text not null,
  "iteracoes" integer not null,
  "verificador_iv" text not null,
  "verificador" text not null
);
create table public.cofre_itens (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "iv" text not null,
  "dados" text not null
);
create table public.configuracoes (
  "chave" text not null,
  "valor" text,
  "updated_at" timestamp with time zone default now() not null
);
create table public.ferramentas_itens (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "pasta_id" uuid not null,
  "tipo" text not null,
  "nome" text not null,
  "descricao" text,
  "plataforma" text,
  "conteudo" text,
  "url" text,
  "dados" jsonb default '{}'::jsonb not null,
  "favorito" boolean default false not null,
  "ordem" integer default 0 not null
);
create table public.ferramentas_pastas (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "nome" text not null,
  "cor" text,
  "ordem" integer default 0 not null
);
create table public.ideias_conteudos (
  "id" uuid default gen_random_uuid() not null,
  "pasta_id" uuid not null,
  "titulo" text not null,
  "formato" text,
  "status" text default 'Não iniciado'::text not null,
  "roteiro_breve" text,
  "roteiro_completo" text,
  "gravado" boolean default false not null,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null,
  "data_agendada" date,
  "origem_ideia_id" uuid,
  "pilar_conteudo" text,
  "publico" text,
  "funcao" text,
  "oferta" boolean default false not null,
  "tema" text,
  "funcao_sugerida" text,
  "funcao_sugerida_incerta" boolean default false not null,
  "esta_semana" boolean default false not null
);
create table public.ideias_grupos (
  "id" uuid default gen_random_uuid() not null,
  "chave" text not null,
  "nome" text not null,
  "cor" text default '#8FA187'::text not null,
  "emoji" text,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null
);
create table public.ideias_pastas (
  "id" uuid default gen_random_uuid() not null,
  "grupo" text not null,
  "nome" text not null,
  "descricao" text,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null,
  "pai_id" uuid,
  "cor" text,
  "emoji" text,
  "origem_pilar_id" uuid
);
create table public.orcamento_pagina (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "token" text default (replace((gen_random_uuid())::text, '-'::text, ''::text) || replace((gen_random_uuid())::text, '-'::text, ''::text)) not null,
  "ativa" boolean default true not null,
  "titulo" text,
  "intro" text,
  "condicoes" text,
  "contato_rotulo" text,
  "contato_link" text,
  "contato_email" text,
  "contato_instagram" text,
  "frase_final" text,
  "tipo" text default 'padrao'::text not null
);
create table public.painel_categorias_tarefa (
  "id" uuid default gen_random_uuid() not null,
  "nome" text not null,
  "cor" text default '#8FA187'::text not null,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null
);
create table public.painel_checklist_dia (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "data" date not null,
  "texto" text not null,
  "feito" boolean default false not null
);
create table public.painel_configuracoes (
  "id" integer default 1 not null,
  "tema" text default 'sistema'::text not null,
  "cor_enfase" text default '#8FA187'::text not null,
  "idioma" text default 'pt'::text not null,
  "fuso_horario" text default 'automatico'::text not null,
  "inicio_semana" text default 'domingo'::text not null,
  "nome" text,
  "updated_at" timestamp with time zone default now() not null,
  "email_remetente" text,
  "email_contato" text
);
create table public.painel_habito_registros (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "habito_id" uuid not null,
  "data" date not null
);
create table public.painel_habitos (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "nome" text not null,
  "tipo_frequencia" text default 'diario'::text not null,
  "frequencia_valor" integer,
  "dias_semana" integer[]
);
create table public.painel_metas (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "nome" text not null,
  "categoria" text not null,
  "valor_atual" numeric default 0 not null,
  "valor_objetivo" numeric not null,
  "unidade" text,
  "prazo" date,
  "principal" boolean default false not null,
  "icone" text
);
create table public.painel_notas_rapidas (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "conteudo" text default ''::text not null
);
create table public.painel_tarefas (
  "id" uuid default gen_random_uuid() not null,
  "titulo" text not null,
  "data" date not null,
  "hora_inicio" time without time zone,
  "hora_fim" time without time zone,
  "feito" boolean default false not null,
  "created_at" timestamp with time zone default now() not null,
  "tipo" text default 'Compromisso'::text not null,
  "recorrencia" text,
  "serie_id" uuid,
  "google_event_id" text,
  "origem" text default 'painel'::text not null,
  "google_updated_at" timestamp with time zone,
  "categoria_id" uuid,
  "dias_semana" integer[],
  "serie_encerrada" boolean default false not null
);
create table public.painel_tarefas_checklist (
  "id" uuid default gen_random_uuid() not null,
  "tarefa_id" uuid not null,
  "texto" text not null,
  "feito" boolean default false not null,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null
);
create table public.planejador_achados (
  "id" uuid default gen_random_uuid() not null,
  "coluna" text not null,
  "conteudo" text not null,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null,
  "observacoes" text,
  "url" text,
  "capa" text,
  "como_usar" text,
  "como_adaptar" text,
  "imagens" text[] default '{}'::text[] not null,
  "post" boolean default false not null,
  "favorito" boolean default false not null
);
create table public.planejador_ganchos (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "objetivo" text not null,
  "texto" text not null
);
create table public.planejador_ideias (
  "id" uuid default gen_random_uuid() not null,
  "pilar_id" uuid not null,
  "titulo" text not null,
  "formato" text,
  "status" text default 'Não iniciado'::text not null,
  "roteiro_breve" text,
  "roteiro_completo" text,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null,
  "data_agendada" date,
  "gravado" boolean default false not null
);
create table public.planejador_pilares (
  "id" uuid default gen_random_uuid() not null,
  "nome" text not null,
  "ordem" integer default 0 not null,
  "created_at" timestamp with time zone default now() not null
);
create table public.planejamento_semanal (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "semana" date not null,
  "tipo" text not null,
  "titulo" text not null,
  "descricao" text,
  "pilar_sugerido" text,
  "achado_id" uuid,
  "status" text default 'pendente'::text not null,
  "ideia_criada_id" uuid
);
create table public.radar_noticias (
  "id" uuid default gen_random_uuid() not null,
  "categoria" text,
  "titulo" text not null,
  "resumo" text,
  "fonte" text,
  "link" text,
  "data_publicacao" timestamp with time zone,
  "usada" boolean default false not null,
  "created_at" timestamp with time zone default now() not null,
  "relevancia" text,
  "adaptacao" text,
  "pilar_sugerido" text
);
create table public.roteiros (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "fonte" text,
  "url" text,
  "perfil" text,
  "de_quem" text default 'outra'::text not null,
  "titulo" text,
  "transcricao" text,
  "legenda" text,
  "postado_em" date,
  "tags" text[] default '{}'::text[] not null,
  "obs" text,
  "status" text default 'pronto'::text not null,
  "erro" text,
  "segmentos" jsonb,
  "estrutura" jsonb,
  "capa" text
);
create table public.ugc_base_contatos (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "marca" text not null,
  "instagram" text,
  "email" text,
  "telefone" text,
  "situacao" text default 'Lead'::text not null,
  "observacao" text,
  "ultimo_contato" date,
  "selecionada" boolean default false not null,
  "ultimo_envio_email" date,
  "nicho" text
);
create table public.ugc_contato_abordagens (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "contato_id" uuid not null,
  "canal" text not null,
  "titulo" text not null,
  "modelo_id" uuid,
  "modelo_nome" text,
  "valores" jsonb default '{}'::jsonb not null,
  "conteudo" text not null,
  "enviada_em" timestamp with time zone,
  "respondida_em" timestamp with time zone,
  "followup_em" timestamp with time zone,
  "encerrada_em" timestamp with time zone
);
create table public.ugc_contratos (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "trabalho_id" uuid,
  "marca" text not null,
  "campanha" text,
  "tipo_trabalho" text,
  "data" date,
  "status" text default 'Pendente assinatura'::text not null,
  "arquivo_path" text,
  "link" text
);
create table public.ugc_formatos_video (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "nome" text not null
);
create table public.ugc_pacotes (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "nome" text not null,
  "marca" text,
  "observacoes" text,
  "itens" jsonb default '[]'::jsonb not null,
  "desconto_pct" numeric default 0 not null,
  "urgencia_pct" numeric default 0 not null,
  "valor_bruto" numeric default 0 not null,
  "valor_final" numeric default 0 not null,
  "publicado" boolean default false not null,
  "descricao_publica" text,
  "destaque" text,
  "tipo" text default 'pacote'::text not null,
  "publicado_bf" boolean default false not null
);
create table public.ugc_precos (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "categoria" text not null,
  "servico" text not null,
  "valor" numeric(10,2),
  "observacoes" text,
  "ordem" integer default 0 not null,
  "eh_percentual" boolean default false not null
);
create table public.ugc_prospeccao (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "marca" text not null,
  "contato" text,
  "origem" text,
  "tipo_trabalho" text,
  "data_contato" date,
  "status" text default 'Para abordar'::text not null,
  "valor_proposto" numeric(10,2),
  "proximo_followup" date,
  "observacoes" text,
  "trabalho_id" uuid
);
create table public.ugc_roteiro_cenas (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "roteiro_id" uuid not null,
  "ordem" integer default 0 not null,
  "fala" text,
  "o_que_fazer" text,
  "tipo_cena" text,
  "cena_gravada" boolean default false not null,
  "cena_conferida" boolean default false not null,
  "faixa_tempo" text,
  "funcao_cena" text,
  "descricao_cena" text,
  "referencias_imagens" jsonb default '[]'::jsonb not null,
  "enquadramento" text,
  "broll" text,
  "texto_tela" text,
  "status_marca" text
);
create table public.ugc_roteiro_comentarios (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "roteiro_id" uuid not null,
  "autor" text,
  "mensagem" text not null
);
create table public.ugc_roteiro_respostas (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "roteiro_id" uuid not null,
  "cena_id" uuid not null,
  "tipo" text not null,
  "texto" text not null,
  "autor" text,
  "resolvida_em" timestamp with time zone
);
create table public.ugc_roteiro_visualizacoes (
  "id" uuid default gen_random_uuid() not null,
  "roteiro_id" uuid not null,
  "created_at" timestamp with time zone default now() not null
);
create table public.ugc_roteiros (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "trabalho_id" uuid,
  "marca" text,
  "produto" text,
  "campanha" text,
  "tipo_conteudo" text,
  "duracao_prevista" text,
  "objetivo" text,
  "observacoes" text,
  "share_token" uuid default gen_random_uuid() not null,
  "status" text default 'Rascunho'::text not null,
  "share_expira_em" timestamp with time zone,
  "pontos_importantes" text,
  "sugestao_legenda" text,
  "marca_cor" text,
  "moodboard_imagens" jsonb default '[]'::jsonb not null,
  "conteudo" text,
  "categoria" text,
  "nicho" text,
  "formato_video" text,
  "conceito" text,
  "cores" jsonb default '[]'::jsonb not null,
  "direcao_cenario" text,
  "direcao_luz" text,
  "direcao_figurino" text,
  "direcao_edicao" text,
  "rascunho" text,
  "tags_conceito" text,
  "formatos" text[] default '{}'::text[] not null,
  "modelo_blocos" boolean default false not null,
  "ganchos" text[] default '{}'::text[] not null,
  "gancho_escolhido" integer,
  "novidade_marca" text,
  "novidade_marca_em" timestamp with time zone
);
create table public.ugc_trabalho_entregaveis (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "trabalho_id" uuid not null,
  "servico" text not null,
  "quantidade" integer default 1 not null,
  "ordem" integer default 0 not null
);
create table public.ugc_trabalhos (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "marca" text not null,
  "campanha" text,
  "produto" text,
  "tipo_trabalho" text not null,
  "contato_email" text,
  "contato_whatsapp" text,
  "origem" text,
  "plataforma" text,
  "status" text default 'Briefing'::text not null,
  "data_entrega" date,
  "valor" numeric(10,2),
  "status_pagamento" text default 'Pendente'::text not null,
  "forma_pagamento" text,
  "data_prevista_pagamento" date,
  "briefing_arquivo_path" text,
  "briefing_link" text,
  "briefing_recebido" boolean default false not null,
  "produto_recebido" boolean default false not null,
  "roteiro_criado" boolean default false not null,
  "roteiro_aprovado" boolean default false not null,
  "gravacao_feita" boolean default false not null,
  "edicao_feita" boolean default false not null,
  "conteudo_enviado_aprovacao" boolean default false not null,
  "alteracoes_feitas" boolean default false not null,
  "conteudo_entregue" boolean default false not null,
  "permuta" boolean default false not null,
  "direitos_uso_ate" date,
  "publicavel" boolean default false not null,
  "portfolio_youtube_id" text,
  "portfolio_categoria" text,
  "destaque" boolean default false not null
);

-- Financeiro (vem do Painel Creator de vidro)
create table public.financeiro_despesas (
  "id" uuid default gen_random_uuid() not null,
  "descricao" text not null,
  "valor" numeric not null,
  "categoria" text,
  "data" date not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null
);
create table public.financeiro_receitas_avulsas (
  "id" uuid default gen_random_uuid() not null,
  "created_at" timestamp with time zone default now() not null,
  "updated_at" timestamp with time zone default now() not null,
  "descricao" text not null,
  "valor" numeric(10,2) not null,
  "data" date not null
);

-- ---------- Chaves, índices e ligações ----------
alter table public.financeiro_despesas add constraint "financeiro_despesas_pkey" PRIMARY KEY (id);
alter table public.financeiro_receitas_avulsas add constraint "financeiro_receitas_avulsas_pkey" PRIMARY KEY (id);
alter table public.cofre_config add constraint "cofre_config_id_check" CHECK ((id = 1));
alter table public.cofre_config add constraint "cofre_config_pkey" PRIMARY KEY (id);
alter table public.cofre_itens add constraint "cofre_itens_pkey" PRIMARY KEY (id);
alter table public.configuracoes add constraint "configuracoes_pkey" PRIMARY KEY (chave);
alter table public.ferramentas_itens add constraint "ferramentas_itens_pkey" PRIMARY KEY (id);
alter table public.ferramentas_itens add constraint "ferramentas_itens_tipo_check" CHECK ((tipo = ANY (ARRAY['prompt'::text, 'prompt_campos'::text, 'texto'::text, 'link'::text, 'checklist'::text, 'processo'::text, 'nota'::text, 'outro'::text])));
alter table public.ferramentas_pastas add constraint "ferramentas_pastas_pkey" PRIMARY KEY (id);
alter table public.ideias_conteudos add constraint "ideias_conteudos_funcao_check" CHECK (((funcao IS NULL) OR (funcao = ANY (ARRAY['Mostra meu trabalho'::text, 'Conecta'::text, 'Ensina'::text]))));
alter table public.ideias_conteudos add constraint "ideias_conteudos_funcao_sugerida_check" CHECK (((funcao_sugerida IS NULL) OR (funcao_sugerida = ANY (ARRAY['Mostra meu trabalho'::text, 'Conecta'::text, 'Ensina'::text]))));
alter table public.ideias_conteudos add constraint "ideias_conteudos_pilar_multiplo_check" CHECK (((pilar_conteudo IS NULL) OR (pilar_conteudo ~ '^(Autoridade|Desejo|Conexão|Oferta)(,(Autoridade|Desejo|Conexão|Oferta))*$'::text)));
alter table public.ideias_conteudos add constraint "ideias_conteudos_pkey" PRIMARY KEY (id);
alter table public.ideias_conteudos add constraint "ideias_conteudos_publico_check" CHECK (((publico IS NULL) OR (publico = ANY (ARRAY['marcas'::text, 'comunidade'::text, 'ambos'::text]))));
alter table public.ideias_grupos add constraint "ideias_grupos_chave_key" UNIQUE (chave);
alter table public.ideias_grupos add constraint "ideias_grupos_pkey" PRIMARY KEY (id);
alter table public.ideias_pastas add constraint "ideias_pastas_pkey" PRIMARY KEY (id);
alter table public.orcamento_pagina add constraint "orcamento_pagina_pkey" PRIMARY KEY (id);
alter table public.orcamento_pagina add constraint "orcamento_pagina_tipo_check" CHECK ((tipo = ANY (ARRAY['padrao'::text, 'blackfriday'::text])));
alter table public.orcamento_pagina add constraint "orcamento_pagina_token_key" UNIQUE (token);
alter table public.painel_categorias_tarefa add constraint "painel_categorias_tarefa_cor_check" CHECK ((cor ~* '^#[0-9a-f]{6}$'::text));
alter table public.painel_categorias_tarefa add constraint "painel_categorias_tarefa_pkey" PRIMARY KEY (id);
alter table public.painel_checklist_dia add constraint "painel_checklist_dia_pkey" PRIMARY KEY (id);
alter table public.painel_configuracoes add constraint "painel_configuracoes_idioma_check" CHECK ((idioma = ANY (ARRAY['pt'::text, 'en'::text])));
alter table public.painel_configuracoes add constraint "painel_configuracoes_inicio_semana_check" CHECK ((inicio_semana = ANY (ARRAY['domingo'::text, 'segunda'::text])));
alter table public.painel_configuracoes add constraint "painel_configuracoes_pkey" PRIMARY KEY (id);
alter table public.painel_configuracoes add constraint "painel_configuracoes_singleton" CHECK ((id = 1));
alter table public.painel_configuracoes add constraint "painel_configuracoes_tema_check" CHECK ((tema = ANY (ARRAY['claro'::text, 'escuro'::text, 'sistema'::text])));
alter table public.painel_habito_registros add constraint "painel_habito_registros_habito_id_data_key" UNIQUE (habito_id, data);
alter table public.painel_habito_registros add constraint "painel_habito_registros_pkey" PRIMARY KEY (id);
alter table public.painel_habitos add constraint "painel_habitos_pkey" PRIMARY KEY (id);
alter table public.painel_habitos add constraint "painel_habitos_tipo_frequencia_check" CHECK ((tipo_frequencia = ANY (ARRAY['diario'::text, 'semana'::text, 'mes'::text, 'dias_especificos'::text])));
alter table public.painel_metas add constraint "painel_metas_categoria_check" CHECK ((categoria = ANY (ARRAY['trabalho'::text, 'dinheiro'::text, 'pessoal'::text])));
alter table public.painel_metas add constraint "painel_metas_pkey" PRIMARY KEY (id);
alter table public.painel_notas_rapidas add constraint "painel_notas_rapidas_pkey" PRIMARY KEY (id);
alter table public.painel_tarefas add constraint "painel_tarefas_origem_check" CHECK ((origem = ANY (ARRAY['painel'::text, 'google'::text])));
alter table public.painel_tarefas add constraint "painel_tarefas_pkey" PRIMARY KEY (id);
alter table public.painel_tarefas add constraint "painel_tarefas_recorrencia_check" CHECK ((recorrencia = ANY (ARRAY['diaria'::text, 'semanal'::text])));
alter table public.painel_tarefas_checklist add constraint "painel_tarefas_checklist_pkey" PRIMARY KEY (id);
alter table public.planejador_achados add constraint "planejador_achados_coluna_check" CHECK ((coluna = ANY (ARRAY['Gancho'::text, 'Frase'::text, 'Formato'::text, 'Carrossel'::text, 'Música'::text, 'CTA'::text, 'Avulso'::text])));
alter table public.planejador_achados add constraint "planejador_achados_pkey" PRIMARY KEY (id);
alter table public.planejador_ganchos add constraint "planejador_ganchos_pkey" PRIMARY KEY (id);
alter table public.planejador_ideias add constraint "planejador_ideias_pkey" PRIMARY KEY (id);
alter table public.planejador_pilares add constraint "planejador_pilares_pkey" PRIMARY KEY (id);
alter table public.planejamento_semanal add constraint "planejamento_semanal_pkey" PRIMARY KEY (id);
alter table public.planejamento_semanal add constraint "planejamento_semanal_status_check" CHECK ((status = ANY (ARRAY['pendente'::text, 'aceita'::text, 'descartada'::text])));
alter table public.planejamento_semanal add constraint "planejamento_semanal_tipo_check" CHECK ((tipo = ANY (ARRAY['ideia'::text, 'achado'::text])));
alter table public.radar_noticias add constraint "radar_noticias_pkey" PRIMARY KEY (id);
alter table public.roteiros add constraint "roteiros_de_quem_check" CHECK ((de_quem = ANY (ARRAY['minha'::text, 'outra'::text])));
alter table public.roteiros add constraint "roteiros_fonte_check" CHECK ((fonte = ANY (ARRAY['instagram'::text, 'tiktok'::text, 'youtube'::text, 'manual'::text])));
alter table public.roteiros add constraint "roteiros_pkey" PRIMARY KEY (id);
alter table public.roteiros add constraint "roteiros_status_check" CHECK ((status = ANY (ARRAY['processando'::text, 'pronto'::text, 'falhou'::text])));
alter table public.ugc_base_contatos add constraint "ugc_base_contatos_pkey" PRIMARY KEY (id);
alter table public.ugc_base_contatos add constraint "ugc_base_contatos_situacao_check" CHECK ((situacao = ANY (ARRAY['Lead'::text, 'Abordagem enviada'::text, 'Conversando'::text, 'Cliente'::text, 'Parada'::text, 'Marca futura'::text])));
alter table public.ugc_contato_abordagens add constraint "ugc_contato_abordagens_canal_check" CHECK ((canal = ANY (ARRAY['email'::text, 'whatsapp'::text, 'instagram'::text, 'plataforma'::text])));
alter table public.ugc_contato_abordagens add constraint "ugc_contato_abordagens_pkey" PRIMARY KEY (id);
alter table public.ugc_contratos add constraint "ugc_contratos_pkey" PRIMARY KEY (id);
alter table public.ugc_contratos add constraint "ugc_contratos_status_check" CHECK ((status = ANY (ARRAY['Pendente assinatura'::text, 'Enviado'::text, 'Assinado'::text, 'Encerrado'::text])));
alter table public.ugc_contratos add constraint "ugc_contratos_tipo_trabalho_check" CHECK ((tipo_trabalho = ANY (ARRAY['UGC'::text, 'Publicidade'::text])));
alter table public.ugc_formatos_video add constraint "ugc_formatos_video_pkey" PRIMARY KEY (id);
alter table public.ugc_pacotes add constraint "ugc_pacotes_pkey" PRIMARY KEY (id);
alter table public.ugc_pacotes add constraint "ugc_pacotes_tipo_check" CHECK ((tipo = ANY (ARRAY['pacote'::text, 'avulso'::text, 'adicional'::text, 'observacao'::text])));
alter table public.ugc_precos add constraint "ugc_precos_categoria_check" CHECK ((categoria = ANY (ARRAY['UGC'::text, 'Publicidade'::text, 'Adicionais'::text])));
alter table public.ugc_precos add constraint "ugc_precos_pkey" PRIMARY KEY (id);
alter table public.ugc_prospeccao add constraint "ugc_prospeccao_origem_check" CHECK ((origem = ANY (ARRAY['Inbound'::text, 'Outbound'::text])));
alter table public.ugc_prospeccao add constraint "ugc_prospeccao_pkey" PRIMARY KEY (id);
alter table public.ugc_prospeccao add constraint "ugc_prospeccao_status_check" CHECK ((status = ANY (ARRAY['Para abordar'::text, 'Contato enviado'::text, 'Aguardando resposta'::text, 'Respondeu'::text, 'Negociação'::text, 'Proposta enviada'::text, 'Fechado'::text, 'Recusado'::text, 'Sem resposta'::text, 'Follow-up'::text])));
alter table public.ugc_prospeccao add constraint "ugc_prospeccao_tipo_trabalho_check" CHECK ((tipo_trabalho = ANY (ARRAY['UGC'::text, 'Publicidade'::text])));
alter table public.ugc_roteiro_cenas add constraint "ugc_roteiro_cenas_pkey" PRIMARY KEY (id);
alter table public.ugc_roteiro_cenas add constraint "ugc_roteiro_cenas_status_marca_check" CHECK (((status_marca IS NULL) OR (status_marca = ANY (ARRAY['aprovada'::text, 'ajuste'::text]))));
alter table public.ugc_roteiro_comentarios add constraint "ugc_roteiro_comentarios_pkey" PRIMARY KEY (id);
alter table public.ugc_roteiro_respostas add constraint "ugc_roteiro_respostas_pkey" PRIMARY KEY (id);
alter table public.ugc_roteiro_respostas add constraint "ugc_roteiro_respostas_texto_check" CHECK ((char_length(texto) <= 2000));
alter table public.ugc_roteiro_respostas add constraint "ugc_roteiro_respostas_tipo_check" CHECK ((tipo = ANY (ARRAY['comentario'::text, 'sugestao'::text])));
alter table public.ugc_roteiro_visualizacoes add constraint "ugc_roteiro_visualizacoes_pkey" PRIMARY KEY (id);
alter table public.ugc_roteiros add constraint "ugc_roteiros_gancho_escolhido_check" CHECK (((gancho_escolhido IS NULL) OR ((gancho_escolhido >= 0) AND (gancho_escolhido <= 2))));
alter table public.ugc_roteiros add constraint "ugc_roteiros_marca_cor_formato" CHECK (((marca_cor IS NULL) OR (marca_cor ~* '^#[0-9a-f]{6}$'::text)));
alter table public.ugc_roteiros add constraint "ugc_roteiros_novidade_marca_check" CHECK (((novidade_marca IS NULL) OR (novidade_marca = ANY (ARRAY['comentario'::text, 'aprovado'::text, 'gancho'::text]))));
alter table public.ugc_roteiros add constraint "ugc_roteiros_pkey" PRIMARY KEY (id);
alter table public.ugc_roteiros add constraint "ugc_roteiros_status_check" CHECK ((status = ANY (ARRAY['Rascunho'::text, 'Enviado'::text, 'Aprovado'::text, 'Ajustes pedidos'::text, 'Entregue'::text])));
alter table public.ugc_trabalho_entregaveis add constraint "ugc_trabalho_entregaveis_pkey" PRIMARY KEY (id);
alter table public.ugc_trabalhos add constraint "ugc_trabalhos_origem_check" CHECK ((origem = ANY (ARRAY['Inbound'::text, 'Outbound'::text, 'Indicação'::text, 'Direto com a marca'::text, 'Agência'::text, 'Plataforma'::text, 'Outro'::text])));
alter table public.ugc_trabalhos add constraint "ugc_trabalhos_pkey" PRIMARY KEY (id);
alter table public.ugc_trabalhos add constraint "ugc_trabalhos_status_check" CHECK ((status = ANY (ARRAY['Briefing'::text, 'Roteiro'::text, 'Aprovação Roteiro'::text, 'Gravação'::text, 'Edição'::text, 'Aprovado'::text, 'Entregue'::text, 'Cancelado'::text])));
alter table public.ugc_trabalhos add constraint "ugc_trabalhos_status_pagamento_check" CHECK ((status_pagamento = ANY (ARRAY['Pendente'::text, 'Recebido'::text])));
alter table public.ugc_trabalhos add constraint "ugc_trabalhos_tipo_trabalho_check" CHECK ((tipo_trabalho = ANY (ARRAY['UGC'::text, 'Publicidade'::text])));
CREATE INDEX ferramentas_itens_favorito_idx ON public.ferramentas_itens USING btree (favorito) WHERE favorito;
CREATE INDEX ferramentas_itens_pasta_idx ON public.ferramentas_itens USING btree (pasta_id);
CREATE INDEX ideias_conteudos_data_agendada_idx ON public.ideias_conteudos USING btree (data_agendada);
CREATE UNIQUE INDEX ideias_conteudos_origem_ideia_idx ON public.ideias_conteudos USING btree (origem_ideia_id) WHERE (origem_ideia_id IS NOT NULL);
CREATE INDEX ideias_conteudos_pasta_idx ON public.ideias_conteudos USING btree (pasta_id);
CREATE INDEX ideias_pastas_grupo_idx ON public.ideias_pastas USING btree (grupo);
CREATE UNIQUE INDEX ideias_pastas_origem_pilar_idx ON public.ideias_pastas USING btree (origem_pilar_id) WHERE (origem_pilar_id IS NOT NULL);
CREATE INDEX ideias_pastas_pai_idx ON public.ideias_pastas USING btree (pai_id);
CREATE UNIQUE INDEX orcamento_pagina_tipo_idx ON public.orcamento_pagina USING btree (tipo);
CREATE INDEX painel_checklist_dia_data_idx ON public.painel_checklist_dia USING btree (data);
CREATE INDEX painel_habito_registros_habito_idx ON public.painel_habito_registros USING btree (habito_id, data);
CREATE INDEX painel_metas_categoria_idx ON public.painel_metas USING btree (categoria);
CREATE INDEX painel_tarefas_data_idx ON public.painel_tarefas USING btree (data);
CREATE UNIQUE INDEX painel_tarefas_google_event_id_idx ON public.painel_tarefas USING btree (google_event_id) WHERE (google_event_id IS NOT NULL);
CREATE INDEX painel_tarefas_serie_id_idx ON public.painel_tarefas USING btree (serie_id);
CREATE INDEX painel_tarefas_checklist_tarefa_idx ON public.painel_tarefas_checklist USING btree (tarefa_id, ordem);
CREATE INDEX planejador_ganchos_objetivo_idx ON public.planejador_ganchos USING btree (objetivo);
CREATE INDEX planejador_ideias_pilar_idx ON public.planejador_ideias USING btree (pilar_id);
CREATE INDEX planejamento_semanal_semana_idx ON public.planejamento_semanal USING btree (semana DESC);
CREATE INDEX planejamento_semanal_status_idx ON public.planejamento_semanal USING btree (status);
CREATE INDEX radar_noticias_created_at_idx ON public.radar_noticias USING btree (created_at DESC);
CREATE UNIQUE INDEX radar_noticias_link_unq ON public.radar_noticias USING btree (link);
CREATE INDEX roteiros_created_at_idx ON public.roteiros USING btree (created_at DESC);
CREATE INDEX ugc_base_contatos_situacao_idx ON public.ugc_base_contatos USING btree (situacao);
CREATE INDEX ugc_contato_abordagens_contato_idx ON public.ugc_contato_abordagens USING btree (contato_id);
CREATE INDEX ugc_contratos_status_idx ON public.ugc_contratos USING btree (status);
CREATE INDEX ugc_precos_categoria_idx ON public.ugc_precos USING btree (categoria, ordem);
CREATE INDEX ugc_prospeccao_status_idx ON public.ugc_prospeccao USING btree (status);
CREATE INDEX ugc_roteiro_cenas_roteiro_id_idx ON public.ugc_roteiro_cenas USING btree (roteiro_id, ordem);
CREATE INDEX ugc_roteiro_comentarios_roteiro_id_idx ON public.ugc_roteiro_comentarios USING btree (roteiro_id, created_at DESC);
CREATE INDEX ugc_roteiro_respostas_roteiro_idx ON public.ugc_roteiro_respostas USING btree (roteiro_id, created_at);
CREATE INDEX ugc_roteiro_visualizacoes_roteiro_id_idx ON public.ugc_roteiro_visualizacoes USING btree (roteiro_id, created_at DESC);
CREATE INDEX ugc_roteiros_trabalho_id_idx ON public.ugc_roteiros USING btree (trabalho_id);
CREATE INDEX ugc_trabalho_entregaveis_trabalho_idx ON public.ugc_trabalho_entregaveis USING btree (trabalho_id, ordem);
CREATE INDEX ugc_trabalhos_data_entrega_idx ON public.ugc_trabalhos USING btree (data_entrega);
CREATE INDEX ugc_trabalhos_status_idx ON public.ugc_trabalhos USING btree (status);
alter table public.ferramentas_itens add constraint "ferramentas_itens_pasta_id_fkey" FOREIGN KEY (pasta_id) REFERENCES ferramentas_pastas(id) ON DELETE CASCADE;
alter table public.ideias_conteudos add constraint "ideias_conteudos_pasta_id_fkey" FOREIGN KEY (pasta_id) REFERENCES ideias_pastas(id) ON DELETE CASCADE;
alter table public.ideias_pastas add constraint "ideias_pastas_pai_id_fkey" FOREIGN KEY (pai_id) REFERENCES ideias_pastas(id) ON DELETE CASCADE;
alter table public.painel_habito_registros add constraint "painel_habito_registros_habito_id_fkey" FOREIGN KEY (habito_id) REFERENCES painel_habitos(id) ON DELETE CASCADE;
alter table public.painel_tarefas add constraint "painel_tarefas_categoria_id_fkey" FOREIGN KEY (categoria_id) REFERENCES painel_categorias_tarefa(id) ON DELETE SET NULL;
alter table public.painel_tarefas_checklist add constraint "painel_tarefas_checklist_tarefa_id_fkey" FOREIGN KEY (tarefa_id) REFERENCES painel_tarefas(id) ON DELETE CASCADE;
alter table public.planejador_ideias add constraint "planejador_ideias_pilar_id_fkey" FOREIGN KEY (pilar_id) REFERENCES planejador_pilares(id) ON DELETE CASCADE;
alter table public.planejamento_semanal add constraint "planejamento_semanal_achado_id_fkey" FOREIGN KEY (achado_id) REFERENCES planejador_achados(id) ON DELETE SET NULL;
alter table public.planejamento_semanal add constraint "planejamento_semanal_ideia_criada_id_fkey" FOREIGN KEY (ideia_criada_id) REFERENCES ideias_conteudos(id) ON DELETE SET NULL;
alter table public.ugc_contato_abordagens add constraint "ugc_contato_abordagens_contato_id_fkey" FOREIGN KEY (contato_id) REFERENCES ugc_base_contatos(id) ON DELETE CASCADE;
alter table public.ugc_contratos add constraint "ugc_contratos_trabalho_id_fkey" FOREIGN KEY (trabalho_id) REFERENCES ugc_trabalhos(id) ON DELETE SET NULL;
alter table public.ugc_prospeccao add constraint "ugc_prospeccao_trabalho_id_fkey" FOREIGN KEY (trabalho_id) REFERENCES ugc_trabalhos(id) ON DELETE SET NULL;
alter table public.ugc_roteiro_cenas add constraint "ugc_roteiro_cenas_roteiro_id_fkey" FOREIGN KEY (roteiro_id) REFERENCES ugc_roteiros(id) ON DELETE CASCADE;
alter table public.ugc_roteiro_comentarios add constraint "ugc_roteiro_comentarios_roteiro_id_fkey" FOREIGN KEY (roteiro_id) REFERENCES ugc_roteiros(id) ON DELETE CASCADE;
alter table public.ugc_roteiro_respostas add constraint "ugc_roteiro_respostas_cena_id_fkey" FOREIGN KEY (cena_id) REFERENCES ugc_roteiro_cenas(id) ON DELETE CASCADE;
alter table public.ugc_roteiro_respostas add constraint "ugc_roteiro_respostas_roteiro_id_fkey" FOREIGN KEY (roteiro_id) REFERENCES ugc_roteiros(id) ON DELETE CASCADE;
alter table public.ugc_roteiro_visualizacoes add constraint "ugc_roteiro_visualizacoes_roteiro_id_fkey" FOREIGN KEY (roteiro_id) REFERENCES ugc_roteiros(id) ON DELETE CASCADE;
alter table public.ugc_roteiros add constraint "ugc_roteiros_trabalho_id_fkey" FOREIGN KEY (trabalho_id) REFERENCES ugc_trabalhos(id) ON DELETE SET NULL;
alter table public.ugc_trabalho_entregaveis add constraint "ugc_trabalho_entregaveis_trabalho_id_fkey" FOREIGN KEY (trabalho_id) REFERENCES ugc_trabalhos(id) ON DELETE CASCADE;

-- ---------- Funções do painel ----------
CREATE OR REPLACE FUNCTION public.painel_substituir_checklist_tarefa(p_tarefa_id uuid, p_itens jsonb)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
begin
  delete from public.painel_tarefas_checklist where tarefa_id = p_tarefa_id;

  insert into public.painel_tarefas_checklist (tarefa_id, texto, feito, ordem)
  select
    p_tarefa_id,
    i->>'texto',
    coalesce((i->>'feito')::boolean, false),
    (i->>'ordem')::int
  from jsonb_array_elements(p_itens) as i;
end;
$function$;
revoke all on function public.painel_substituir_checklist_tarefa(p_tarefa_id uuid, p_itens jsonb) from public, anon;
grant execute on function public.painel_substituir_checklist_tarefa(p_tarefa_id uuid, p_itens jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ugc_recalcular_status_roteiro(p_roteiro_id uuid)
 RETURNS text
 LANGUAGE plpgsql
AS $function$
declare
  v_atual text;
  v_novo text;
  v_trabalho uuid;
  v_total int;
  v_aprovadas int;
  v_ajustes int;
begin
  select status, trabalho_id into v_atual, v_trabalho
  from public.ugc_roteiros where id = p_roteiro_id;
  if not found then
    return null;
  end if;

  select count(*),
         count(*) filter (where status_marca = 'aprovada'),
         count(*) filter (where status_marca = 'ajuste')
    into v_total, v_aprovadas, v_ajustes
  from public.ugc_roteiro_cenas where roteiro_id = p_roteiro_id;

  v_novo := v_atual;
  if v_atual <> 'Entregue' then
    if v_ajustes > 0 then
      v_novo := 'Ajustes pedidos';
    elsif v_total > 0 and v_aprovadas = v_total then
      v_novo := 'Aprovado';
    elsif v_atual in ('Aprovado', 'Ajustes pedidos') then
      v_novo := 'Enviado';
    end if;
  end if;

  if v_novo <> v_atual then
    update public.ugc_roteiros set status = v_novo where id = p_roteiro_id;
    if v_trabalho is not null then
      if v_novo = 'Aprovado' then
        update public.ugc_trabalhos set roteiro_criado = true, roteiro_aprovado = true where id = v_trabalho;
      elsif v_atual = 'Aprovado' then
        update public.ugc_trabalhos set roteiro_aprovado = false where id = v_trabalho;
      end if;
    end if;
  end if;

  return v_novo;
end;
$function$;
revoke all on function public.ugc_recalcular_status_roteiro(p_roteiro_id uuid) from public, anon;
grant execute on function public.ugc_recalcular_status_roteiro(p_roteiro_id uuid) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ugc_salvar_blocos(p_roteiro_id uuid, p_cenas jsonb)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
begin
  -- tira só as cenas que sumiram da lista
  delete from public.ugc_roteiro_cenas
  where roteiro_id = p_roteiro_id
    and id not in (
      select (c->>'id')::uuid from jsonb_array_elements(p_cenas) as c where c->>'id' is not null
    );

  -- as que já existem são atualizadas (mesmo id); as novas são criadas
  insert into public.ugc_roteiro_cenas
    (id, roteiro_id, ordem, funcao_cena, faixa_tempo, fala, descricao_cena, enquadramento, broll, texto_tela, referencias_imagens)
  select
    coalesce((c->>'id')::uuid, gen_random_uuid()),
    p_roteiro_id,
    (c->>'ordem')::int,
    c->>'funcao_cena',
    c->>'faixa_tempo',
    c->>'fala',
    c->>'descricao_cena',
    c->>'enquadramento',
    c->>'broll',
    c->>'texto_tela',
    coalesce(c->'referencias_imagens', '[]'::jsonb)
  from jsonb_array_elements(p_cenas) as c
  on conflict (id) do update set
    ordem = excluded.ordem,
    funcao_cena = excluded.funcao_cena,
    faixa_tempo = excluded.faixa_tempo,
    fala = excluded.fala,
    descricao_cena = excluded.descricao_cena,
    enquadramento = excluded.enquadramento,
    broll = excluded.broll,
    texto_tela = excluded.texto_tela,
    referencias_imagens = excluded.referencias_imagens
  where public.ugc_roteiro_cenas.roteiro_id = excluded.roteiro_id;
end;
$function$;
revoke all on function public.ugc_salvar_blocos(p_roteiro_id uuid, p_cenas jsonb) from public, anon;
grant execute on function public.ugc_salvar_blocos(p_roteiro_id uuid, p_cenas jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ugc_substituir_cenas(p_roteiro_id uuid, p_cenas jsonb)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
begin
  delete from public.ugc_roteiro_cenas where roteiro_id = p_roteiro_id;

  insert into public.ugc_roteiro_cenas (roteiro_id, ordem, fala, o_que_fazer, tipo_cena, descricao_cena, cena_gravada, cena_conferida, faixa_tempo, funcao_cena, referencias_imagens)
  select
    p_roteiro_id,
    (c->>'ordem')::int,
    c->>'fala',
    c->>'o_que_fazer',
    c->>'tipo_cena',
    c->>'descricao_cena',
    coalesce((c->>'cena_gravada')::boolean, false),
    coalesce((c->>'cena_conferida')::boolean, false),
    c->>'faixa_tempo',
    c->>'funcao_cena',
    coalesce(c->'referencias_imagens', '[]'::jsonb)
  from jsonb_array_elements(p_cenas) as c;
end;
$function$;
revoke all on function public.ugc_substituir_cenas(p_roteiro_id uuid, p_cenas jsonb) from public, anon;
grant execute on function public.ugc_substituir_cenas(p_roteiro_id uuid, p_cenas jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ugc_substituir_entregaveis(p_trabalho_id uuid, p_entregaveis jsonb)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
begin
  delete from public.ugc_trabalho_entregaveis where trabalho_id = p_trabalho_id;

  insert into public.ugc_trabalho_entregaveis (trabalho_id, servico, quantidade, ordem)
  select
    p_trabalho_id,
    e->>'servico',
    coalesce((e->>'quantidade')::int, 1),
    (e->>'ordem')::int
  from jsonb_array_elements(p_entregaveis) as e;
end;
$function$;
revoke all on function public.ugc_substituir_entregaveis(p_trabalho_id uuid, p_entregaveis jsonb) from public, anon;
grant execute on function public.ugc_substituir_entregaveis(p_trabalho_id uuid, p_entregaveis jsonb) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.orcamento_publico(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  pg public.orcamento_pagina;
  lista jsonb;
  token_bf text;
begin
  select * into pg from public.orcamento_pagina where token = p_token and ativa limit 1;
  if not found then
    return null;
  end if;

  -- o link da Black Friday (se estiver ligado), pra faixa do link normal levar até ele
  select token into token_bf from public.orcamento_pagina where tipo = 'blackfriday' and ativa limit 1;

  select coalesce(jsonb_agg(
           jsonb_build_object(
             'nome', p.nome,
             'descricao', p.descricao_publica,
             'destaque', p.destaque,
             'tipo', p.tipo,
             'itens', (
               select coalesce(jsonb_agg(jsonb_build_object('servico', i->>'servico', 'quantidade', i->'quantidade')), '[]'::jsonb)
               from jsonb_array_elements(p.itens) i
             ),
             'desconto_pct', p.desconto_pct,
             'valor_bruto', p.valor_bruto,
             'valor_final', p.valor_final
           ) order by p.created_at
         ), '[]'::jsonb)
    into lista
    from public.ugc_pacotes p
   where case when pg.tipo = 'blackfriday' then p.publicado_bf else p.publicado end;

  return jsonb_build_object(
    'tipo_pagina', pg.tipo,
    'link_black_friday', case when pg.tipo = 'blackfriday' then null else token_bf end,
    'titulo', pg.titulo,
    'intro', pg.intro,
    'condicoes', pg.condicoes,
    'frase_final', pg.frase_final,
    'contato_rotulo', pg.contato_rotulo,
    'contato_link', pg.contato_link,
    'contato_email', pg.contato_email,
    'contato_instagram', pg.contato_instagram,
    'pacotes', lista
  );
end;
$function$;
revoke all on function public.orcamento_publico(p_token text) from public, anon;
grant execute on function public.orcamento_publico(p_token text) to anon, authenticated, service_role;

-- ---------- Segurança: só a dona entra ----------
alter table public.cofre_config enable row level security;
revoke all on public.cofre_config from anon;
grant select, insert, update, delete on public.cofre_config to authenticated;
grant all on public.cofre_config to service_role;
alter table public.cofre_itens enable row level security;
revoke all on public.cofre_itens from anon;
grant select, insert, update, delete on public.cofre_itens to authenticated;
grant all on public.cofre_itens to service_role;
alter table public.configuracoes enable row level security;
revoke all on public.configuracoes from anon;
grant select, insert, update, delete on public.configuracoes to authenticated;
grant all on public.configuracoes to service_role;
alter table public.ferramentas_itens enable row level security;
revoke all on public.ferramentas_itens from anon;
grant select, insert, update, delete on public.ferramentas_itens to authenticated;
grant all on public.ferramentas_itens to service_role;
alter table public.ferramentas_pastas enable row level security;
revoke all on public.ferramentas_pastas from anon;
grant select, insert, update, delete on public.ferramentas_pastas to authenticated;
grant all on public.ferramentas_pastas to service_role;
alter table public.ideias_conteudos enable row level security;
revoke all on public.ideias_conteudos from anon;
grant select, insert, update, delete on public.ideias_conteudos to authenticated;
grant all on public.ideias_conteudos to service_role;
alter table public.ideias_grupos enable row level security;
revoke all on public.ideias_grupos from anon;
grant select, insert, update, delete on public.ideias_grupos to authenticated;
grant all on public.ideias_grupos to service_role;
alter table public.ideias_pastas enable row level security;
revoke all on public.ideias_pastas from anon;
grant select, insert, update, delete on public.ideias_pastas to authenticated;
grant all on public.ideias_pastas to service_role;
alter table public.orcamento_pagina enable row level security;
revoke all on public.orcamento_pagina from anon;
grant select, insert, update, delete on public.orcamento_pagina to authenticated;
grant all on public.orcamento_pagina to service_role;
alter table public.painel_categorias_tarefa enable row level security;
revoke all on public.painel_categorias_tarefa from anon;
grant select, insert, update, delete on public.painel_categorias_tarefa to authenticated;
grant all on public.painel_categorias_tarefa to service_role;
alter table public.painel_checklist_dia enable row level security;
revoke all on public.painel_checklist_dia from anon;
grant select, insert, update, delete on public.painel_checklist_dia to authenticated;
grant all on public.painel_checklist_dia to service_role;
alter table public.painel_configuracoes enable row level security;
revoke all on public.painel_configuracoes from anon;
grant select, insert, update, delete on public.painel_configuracoes to authenticated;
grant all on public.painel_configuracoes to service_role;
alter table public.painel_habito_registros enable row level security;
revoke all on public.painel_habito_registros from anon;
grant select, insert, update, delete on public.painel_habito_registros to authenticated;
grant all on public.painel_habito_registros to service_role;
alter table public.painel_habitos enable row level security;
revoke all on public.painel_habitos from anon;
grant select, insert, update, delete on public.painel_habitos to authenticated;
grant all on public.painel_habitos to service_role;
alter table public.painel_metas enable row level security;
revoke all on public.painel_metas from anon;
grant select, insert, update, delete on public.painel_metas to authenticated;
grant all on public.painel_metas to service_role;
alter table public.painel_notas_rapidas enable row level security;
revoke all on public.painel_notas_rapidas from anon;
grant select, insert, update, delete on public.painel_notas_rapidas to authenticated;
grant all on public.painel_notas_rapidas to service_role;
alter table public.painel_tarefas enable row level security;
revoke all on public.painel_tarefas from anon;
grant select, insert, update, delete on public.painel_tarefas to authenticated;
grant all on public.painel_tarefas to service_role;
alter table public.painel_tarefas_checklist enable row level security;
revoke all on public.painel_tarefas_checklist from anon;
grant select, insert, update, delete on public.painel_tarefas_checklist to authenticated;
grant all on public.painel_tarefas_checklist to service_role;
alter table public.planejador_achados enable row level security;
revoke all on public.planejador_achados from anon;
grant select, insert, update, delete on public.planejador_achados to authenticated;
grant all on public.planejador_achados to service_role;
alter table public.planejador_ganchos enable row level security;
revoke all on public.planejador_ganchos from anon;
grant select, insert, update, delete on public.planejador_ganchos to authenticated;
grant all on public.planejador_ganchos to service_role;
alter table public.planejador_ideias enable row level security;
revoke all on public.planejador_ideias from anon;
grant select, insert, update, delete on public.planejador_ideias to authenticated;
grant all on public.planejador_ideias to service_role;
alter table public.planejador_pilares enable row level security;
revoke all on public.planejador_pilares from anon;
grant select, insert, update, delete on public.planejador_pilares to authenticated;
grant all on public.planejador_pilares to service_role;
alter table public.planejamento_semanal enable row level security;
revoke all on public.planejamento_semanal from anon;
grant select, insert, update, delete on public.planejamento_semanal to authenticated;
grant all on public.planejamento_semanal to service_role;
alter table public.radar_noticias enable row level security;
revoke all on public.radar_noticias from anon;
grant select, insert, update, delete on public.radar_noticias to authenticated;
grant all on public.radar_noticias to service_role;
alter table public.roteiros enable row level security;
revoke all on public.roteiros from anon;
grant select, insert, update, delete on public.roteiros to authenticated;
grant all on public.roteiros to service_role;
alter table public.ugc_base_contatos enable row level security;
revoke all on public.ugc_base_contatos from anon;
grant select, insert, update, delete on public.ugc_base_contatos to authenticated;
grant all on public.ugc_base_contatos to service_role;
alter table public.ugc_contato_abordagens enable row level security;
revoke all on public.ugc_contato_abordagens from anon;
grant select, insert, update, delete on public.ugc_contato_abordagens to authenticated;
grant all on public.ugc_contato_abordagens to service_role;
alter table public.ugc_contratos enable row level security;
revoke all on public.ugc_contratos from anon;
grant select, insert, update, delete on public.ugc_contratos to authenticated;
grant all on public.ugc_contratos to service_role;
alter table public.ugc_formatos_video enable row level security;
revoke all on public.ugc_formatos_video from anon;
grant select, insert, update, delete on public.ugc_formatos_video to authenticated;
grant all on public.ugc_formatos_video to service_role;
alter table public.ugc_pacotes enable row level security;
revoke all on public.ugc_pacotes from anon;
grant select, insert, update, delete on public.ugc_pacotes to authenticated;
grant all on public.ugc_pacotes to service_role;
alter table public.ugc_precos enable row level security;
revoke all on public.ugc_precos from anon;
grant select, insert, update, delete on public.ugc_precos to authenticated;
grant all on public.ugc_precos to service_role;
alter table public.ugc_prospeccao enable row level security;
revoke all on public.ugc_prospeccao from anon;
grant select, insert, update, delete on public.ugc_prospeccao to authenticated;
grant all on public.ugc_prospeccao to service_role;
alter table public.ugc_roteiro_cenas enable row level security;
revoke all on public.ugc_roteiro_cenas from anon;
grant select, insert, update, delete on public.ugc_roteiro_cenas to authenticated;
grant all on public.ugc_roteiro_cenas to service_role;
alter table public.ugc_roteiro_comentarios enable row level security;
revoke all on public.ugc_roteiro_comentarios from anon;
grant select, insert, update, delete on public.ugc_roteiro_comentarios to authenticated;
grant all on public.ugc_roteiro_comentarios to service_role;
alter table public.ugc_roteiro_respostas enable row level security;
revoke all on public.ugc_roteiro_respostas from anon;
grant select, insert, update, delete on public.ugc_roteiro_respostas to authenticated;
grant all on public.ugc_roteiro_respostas to service_role;
alter table public.ugc_roteiro_visualizacoes enable row level security;
revoke all on public.ugc_roteiro_visualizacoes from anon;
grant select, insert, update, delete on public.ugc_roteiro_visualizacoes to authenticated;
grant all on public.ugc_roteiro_visualizacoes to service_role;
alter table public.ugc_roteiros enable row level security;
revoke all on public.ugc_roteiros from anon;
grant select, insert, update, delete on public.ugc_roteiros to authenticated;
grant all on public.ugc_roteiros to service_role;
alter table public.ugc_trabalho_entregaveis enable row level security;
revoke all on public.ugc_trabalho_entregaveis from anon;
grant select, insert, update, delete on public.ugc_trabalho_entregaveis to authenticated;
grant all on public.ugc_trabalho_entregaveis to service_role;
alter table public.ugc_trabalhos enable row level security;
revoke all on public.ugc_trabalhos from anon;
grant select, insert, update, delete on public.ugc_trabalhos to authenticated;
grant all on public.ugc_trabalhos to service_role;
create policy "Painel: escrita autenticada da config do cofre" on public.cofre_config as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: leitura autenticada da config do cofre" on public.cofre_config as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada do cofre" on public.cofre_itens as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada do cofre" on public.cofre_itens as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada do cofre" on public.cofre_itens as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada do cofre" on public.cofre_itens as permissive for select to authenticated
  using (public.is_owner());
create policy "Configurações: atualização" on public.configuracoes as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Configurações: exclusão" on public.configuracoes as permissive for delete to authenticated
  using (public.is_owner());
create policy "Configurações: inserção" on public.configuracoes as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Configurações: leitura" on public.configuracoes as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de ferramentas" on public.ferramentas_itens as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de ferramentas" on public.ferramentas_itens as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de ferramentas" on public.ferramentas_itens as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de ferramentas" on public.ferramentas_itens as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de pastas de ferramentas" on public.ferramentas_pastas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de pastas de ferramentas" on public.ferramentas_pastas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de pastas de ferramentas" on public.ferramentas_pastas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de pastas de ferramentas" on public.ferramentas_pastas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização de conteúdos de ideias" on public.ideias_conteudos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: criação de conteúdos de ideias" on public.ideias_conteudos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão de conteúdos de ideias" on public.ideias_conteudos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura de conteúdos de ideias" on public.ideias_conteudos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização de pastas principais de ideias" on public.ideias_grupos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: criação de pastas principais de ideias" on public.ideias_grupos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão de pastas principais de ideias" on public.ideias_grupos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura de pastas principais de ideias" on public.ideias_grupos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização de pastas de ideias" on public.ideias_pastas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: criação de pastas de ideias" on public.ideias_pastas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão de pastas de ideias" on public.ideias_pastas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura de pastas de ideias" on public.ideias_pastas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada da página de orçamento" on public.orcamento_pagina as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada da página de orçamento" on public.orcamento_pagina as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada da página de orçamento" on public.orcamento_pagina as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada da página de orçamento" on public.orcamento_pagina as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de categorias de tarefa" on public.painel_categorias_tarefa as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de categorias de tarefa" on public.painel_categorias_tarefa as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de categorias de tarefa" on public.painel_categorias_tarefa as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de categorias de tarefa" on public.painel_categorias_tarefa as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada do checklist do dia" on public.painel_checklist_dia as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada do checklist do dia" on public.painel_checklist_dia as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada do checklist do dia" on public.painel_checklist_dia as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada do checklist do dia" on public.painel_checklist_dia as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de configurações" on public.painel_configuracoes as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de configurações" on public.painel_configuracoes as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de configurações" on public.painel_configuracoes as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de configurações" on public.painel_configuracoes as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: escrita autenticada de registros de hábito" on public.painel_habito_registros as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de registros de hábito" on public.painel_habito_registros as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de registros de hábito" on public.painel_habito_registros as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de hábitos" on public.painel_habitos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de hábitos" on public.painel_habitos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de hábitos" on public.painel_habitos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de hábitos" on public.painel_habitos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de metas" on public.painel_metas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de metas" on public.painel_metas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de metas" on public.painel_metas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de metas" on public.painel_metas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de notas rápidas" on public.painel_notas_rapidas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de notas rápidas" on public.painel_notas_rapidas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de notas rápidas" on public.painel_notas_rapidas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de notas rápidas" on public.painel_notas_rapidas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de tarefas" on public.painel_tarefas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de tarefas" on public.painel_tarefas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de tarefas" on public.painel_tarefas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de tarefas" on public.painel_tarefas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de checklist de tarefas" on public.painel_tarefas_checklist as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de checklist de tarefas" on public.painel_tarefas_checklist as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de checklist de tarefas" on public.painel_tarefas_checklist as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de checklist de tarefas" on public.painel_tarefas_checklist as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de achados" on public.planejador_achados as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de achados" on public.planejador_achados as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de achados" on public.planejador_achados as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de achados" on public.planejador_achados as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização de ganchos" on public.planejador_ganchos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: criação de ganchos" on public.planejador_ganchos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão de ganchos" on public.planejador_ganchos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura de ganchos" on public.planejador_ganchos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de ideias" on public.planejador_ideias as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de ideias" on public.planejador_ideias as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de ideias" on public.planejador_ideias as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de ideias" on public.planejador_ideias as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de pilares" on public.planejador_pilares as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de pilares" on public.planejador_pilares as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de pilares" on public.planejador_pilares as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de pilares" on public.planejador_pilares as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização do planejamento semanal" on public.planejamento_semanal as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita do planejamento semanal" on public.planejamento_semanal as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão do planejamento semanal" on public.planejamento_semanal as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura do planejamento semanal" on public.planejamento_semanal as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada do radar" on public.radar_noticias as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada do radar" on public.radar_noticias as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada do radar" on public.radar_noticias as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada do radar" on public.radar_noticias as permissive for select to authenticated
  using (public.is_owner());
create policy "Roteiros: atualização" on public.roteiros as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Roteiros: exclusão" on public.roteiros as permissive for delete to authenticated
  using (public.is_owner());
create policy "Roteiros: inserção" on public.roteiros as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Roteiros: leitura" on public.roteiros as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de base de contatos UGC" on public.ugc_base_contatos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de base de contatos UGC" on public.ugc_base_contatos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de base de contatos UGC" on public.ugc_base_contatos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de base de contatos UGC" on public.ugc_base_contatos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de abordagens" on public.ugc_contato_abordagens as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de abordagens" on public.ugc_contato_abordagens as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de abordagens" on public.ugc_contato_abordagens as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de abordagens" on public.ugc_contato_abordagens as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de contratos UGC" on public.ugc_contratos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de contratos UGC" on public.ugc_contratos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de contratos UGC" on public.ugc_contratos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de contratos UGC" on public.ugc_contratos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização de formatos de vídeo" on public.ugc_formatos_video as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: criação de formatos de vídeo" on public.ugc_formatos_video as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão de formatos de vídeo" on public.ugc_formatos_video as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura de formatos de vídeo" on public.ugc_formatos_video as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de pacotes UGC" on public.ugc_pacotes as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de pacotes UGC" on public.ugc_pacotes as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de pacotes UGC" on public.ugc_pacotes as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de pacotes UGC" on public.ugc_pacotes as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de preços UGC" on public.ugc_precos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de preços UGC" on public.ugc_precos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de preços UGC" on public.ugc_precos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de preços UGC" on public.ugc_precos as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de prospecção UGC" on public.ugc_prospeccao as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de prospecção UGC" on public.ugc_prospeccao as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de prospecção UGC" on public.ugc_prospeccao as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de prospecção UGC" on public.ugc_prospeccao as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de cenas UGC" on public.ugc_roteiro_cenas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de cenas UGC" on public.ugc_roteiro_cenas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de cenas UGC" on public.ugc_roteiro_cenas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de cenas UGC" on public.ugc_roteiro_cenas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: exclusão autenticada de comentários de roteiro" on public.ugc_roteiro_comentarios as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de comentários de roteiro" on public.ugc_roteiro_comentarios as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização de respostas de roteiro" on public.ugc_roteiro_respostas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: exclusão de respostas de roteiro" on public.ugc_roteiro_respostas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura de respostas de roteiro" on public.ugc_roteiro_respostas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: apagar visualizações de roteiro" on public.ugc_roteiro_visualizacoes as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de visualizações de roteiro" on public.ugc_roteiro_visualizacoes as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de roteiros UGC" on public.ugc_roteiros as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de roteiros UGC" on public.ugc_roteiros as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de roteiros UGC" on public.ugc_roteiros as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de roteiros UGC" on public.ugc_roteiros as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de entregáveis UGC" on public.ugc_trabalho_entregaveis as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de entregáveis UGC" on public.ugc_trabalho_entregaveis as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de entregáveis UGC" on public.ugc_trabalho_entregaveis as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de entregáveis UGC" on public.ugc_trabalho_entregaveis as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de trabalhos UGC" on public.ugc_trabalhos as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de trabalhos UGC" on public.ugc_trabalhos as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de trabalhos UGC" on public.ugc_trabalhos as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de trabalhos UGC" on public.ugc_trabalhos as permissive for select to authenticated
  using (public.is_owner());

-- Financeiro: só a dona
alter table public.financeiro_despesas enable row level security;
revoke all on public.financeiro_despesas from anon;
grant select, insert, update, delete on public.financeiro_despesas to authenticated;
grant all on public.financeiro_despesas to service_role;
alter table public.financeiro_receitas_avulsas enable row level security;
revoke all on public.financeiro_receitas_avulsas from anon;
grant select, insert, update, delete on public.financeiro_receitas_avulsas to authenticated;
grant all on public.financeiro_receitas_avulsas to service_role;
create policy "Painel: atualização autenticada de despesas" on public.financeiro_despesas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de despesas" on public.financeiro_despesas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de despesas" on public.financeiro_despesas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de despesas" on public.financeiro_despesas as permissive for select to authenticated
  using (public.is_owner());
create policy "Painel: atualização autenticada de receitas avulsas" on public.financeiro_receitas_avulsas as permissive for update to authenticated
  using (public.is_owner())
  with check (public.is_owner());
create policy "Painel: escrita autenticada de receitas avulsas" on public.financeiro_receitas_avulsas as permissive for insert to authenticated
  with check (public.is_owner());
create policy "Painel: exclusão autenticada de receitas avulsas" on public.financeiro_receitas_avulsas as permissive for delete to authenticated
  using (public.is_owner());
create policy "Painel: leitura autenticada de receitas avulsas" on public.financeiro_receitas_avulsas as permissive for select to authenticated
  using (public.is_owner());

-- ---------- Pastas de arquivos ----------
insert into storage.buckets (id, name, public) values ('achados-imagens', 'achados-imagens', true) on conflict (id) do nothing;
insert into storage.buckets (id, name, public) values ('portfolio-imagens', 'portfolio-imagens', true) on conflict (id) do nothing;
insert into storage.buckets (id, name, public) values ('ugc-arquivos', 'ugc-arquivos', false) on conflict (id) do nothing;
insert into storage.buckets (id, name, public) values ('ugc-roteiro-referencias', 'ugc-roteiro-referencias', true) on conflict (id) do nothing;
drop policy if exists "Painel: atualização autenticada de arquivos UGC" on storage.objects;
create policy "Painel: atualização autenticada de arquivos UGC" on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'ugc-arquivos'::text) AND public.is_owner()))
  with check (((bucket_id = 'ugc-arquivos'::text) AND public.is_owner()));
drop policy if exists "Painel: atualização autenticada de referências de roteiro" on storage.objects;
create policy "Painel: atualização autenticada de referências de roteiro" on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'ugc-roteiro-referencias'::text) AND public.is_owner()))
  with check (((bucket_id = 'ugc-roteiro-referencias'::text) AND public.is_owner()));
drop policy if exists "Painel: atualização das imagens do portfólio" on storage.objects;
create policy "Painel: atualização das imagens do portfólio" on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'portfolio-imagens'::text) AND public.is_owner()))
  with check (((bucket_id = 'portfolio-imagens'::text) AND public.is_owner()));
drop policy if exists "Painel: atualização das imagens dos achados" on storage.objects;
create policy "Painel: atualização das imagens dos achados" on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'achados-imagens'::text) AND public.is_owner()))
  with check (((bucket_id = 'achados-imagens'::text) AND public.is_owner()));
drop policy if exists "Painel: escrita autenticada de arquivos UGC" on storage.objects;
create policy "Painel: escrita autenticada de arquivos UGC" on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'ugc-arquivos'::text) AND public.is_owner()));
drop policy if exists "Painel: escrita autenticada de referências de roteiro" on storage.objects;
create policy "Painel: escrita autenticada de referências de roteiro" on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'ugc-roteiro-referencias'::text) AND public.is_owner()));
drop policy if exists "Painel: escrita das imagens do portfólio" on storage.objects;
create policy "Painel: escrita das imagens do portfólio" on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'portfolio-imagens'::text) AND public.is_owner()));
drop policy if exists "Painel: escrita das imagens dos achados" on storage.objects;
create policy "Painel: escrita das imagens dos achados" on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'achados-imagens'::text) AND public.is_owner()));
drop policy if exists "Painel: exclusão autenticada de arquivos UGC" on storage.objects;
create policy "Painel: exclusão autenticada de arquivos UGC" on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'ugc-arquivos'::text) AND public.is_owner()));
drop policy if exists "Painel: exclusão autenticada de referências de roteiro" on storage.objects;
create policy "Painel: exclusão autenticada de referências de roteiro" on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'ugc-roteiro-referencias'::text) AND public.is_owner()));
drop policy if exists "Painel: exclusão das imagens do portfólio" on storage.objects;
create policy "Painel: exclusão das imagens do portfólio" on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'portfolio-imagens'::text) AND public.is_owner()));
drop policy if exists "Painel: exclusão das imagens dos achados" on storage.objects;
create policy "Painel: exclusão das imagens dos achados" on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'achados-imagens'::text) AND public.is_owner()));
drop policy if exists "Painel: leitura autenticada de arquivos UGC" on storage.objects;
create policy "Painel: leitura autenticada de arquivos UGC" on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'ugc-arquivos'::text) AND public.is_owner()));
drop policy if exists "Painel: leitura pública das imagens dos achados" on storage.objects;
create policy "Painel: leitura pública das imagens dos achados" on storage.objects as permissive for select to public
  using ((bucket_id = 'achados-imagens'::text));
drop policy if exists "Painel: leitura pública de referências de roteiro" on storage.objects;
create policy "Painel: leitura pública de referências de roteiro" on storage.objects as permissive for select to public
  using ((bucket_id = 'ugc-roteiro-referencias'::text));

-- ---------- Primeiros itens (a dona edita ou apaga depois) ----------
insert into public.painel_configuracoes (id) values (1) on conflict (id) do nothing;

insert into public.painel_categorias_tarefa (nome, cor, ordem) values
  ('Trabalho', '#8FA187', 0),
  ('Reunião', '#4b3935', 1),
  ('Pessoal', '#FFF7C5', 2),
  ('Importante/Urgente', '#86a6c6', 3);

insert into public.ideias_grupos (chave, nome, cor, ordem) values
  ('quadro', 'Quadros', '#8FA187', 0),
  ('serie', 'Séries', '#4b3935', 1),
  ('tema', 'Conteúdos', '#FFF7C5', 2);

insert into public.orcamento_pagina (titulo, intro, contato_rotulo)
values ('Orçamentos', 'Pacotes e valores de UGC e publicidade.', 'Fale comigo');

-- --------------------------------------------------------------------------
-- Link público /roteiro/ (chamado sem login, só com id + token)
-- --------------------------------------------------------------------------

-- Acende o "tem novidade" no roteiro. Escolher gancho não passa por cima de um
-- aviso que ainda não foi visto. Uso interno (não é chamada pelo site).
create or replace function public.ugc_roteiro_marcar_novidade(p_roteiro_id uuid, p_tipo text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.ugc_roteiros
  set novidade_marca = p_tipo, novidade_marca_em = now()
  where id = p_roteiro_id
    and not (p_tipo = 'gancho' and novidade_marca is not null);
end;
$$;
revoke execute on function public.ugc_roteiro_marcar_novidade(uuid, text) from public, anon, authenticated;

-- Leitura da ficha. Lista cada campo que devolve; nunca devolve o token, a
-- validade, observações internas nem a campanha vinculada.
create or replace function public.roteiro_publico(p_id uuid, p_token uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_cenas jsonb;
  v_respostas jsonb;
  v_criadora jsonb := '{}'::jsonb;
begin
  select id, share_token, share_expira_em,
         marca, produto, campanha, tipo_conteudo, duracao_prevista, conteudo, marca_cor,
         moodboard_imagens, conceito, direcao_cenario, direcao_luz, direcao_figurino, direcao_edicao,
         cores, formato_video, formatos, tags_conceito, ganchos, modelo_blocos, status, gancho_escolhido
    into r
  from public.ugc_roteiros
  where id = p_id;

  if not found or p_token is null or r.share_token is distinct from p_token then
    return jsonb_build_object('ok', false, 'error', 'link inválido');
  end if;
  if r.share_expira_em is not null and r.share_expira_em < now() then
    return jsonb_build_object('ok', false, 'error', 'link expirado');
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', c.id, 'ordem', c.ordem, 'fala', c.fala, 'o_que_fazer', c.o_que_fazer,
           'tipo_cena', c.tipo_cena, 'descricao_cena', c.descricao_cena, 'faixa_tempo', c.faixa_tempo,
           'funcao_cena', c.funcao_cena, 'referencias_imagens', c.referencias_imagens,
           'enquadramento', c.enquadramento, 'broll', c.broll, 'texto_tela', c.texto_tela,
           'status_marca', c.status_marca
         ) order by c.ordem), '[]'::jsonb)
    into v_cenas
  from public.ugc_roteiro_cenas c
  where c.roteiro_id = p_id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'cena_id', x.cena_id, 'tipo', x.tipo, 'texto', x.texto, 'autor', x.autor, 'created_at', x.created_at
         ) order by x.created_at), '[]'::jsonb)
    into v_respostas
  from public.ugc_roteiro_respostas x
  where x.roteiro_id = p_id;

  -- nome e @ da criadora, do que está cadastrado no portfólio
  begin
    select jsonb_build_object(
             'nome', (select nullif(trim(texto_pt), '') from public.portfolio_itens where tipo = 'texto' and categoria = 'nome' order by created_at desc limit 1),
             'instagram', (select nullif(trim(texto_pt), '') from public.portfolio_itens where tipo = 'contato' and categoria = 'instagram' order by created_at desc limit 1)
           )
      into v_criadora;
  exception when others then
    v_criadora := '{}'::jsonb;
  end;

  -- registra que a marca abriu o link (se falhar, a ficha abre do mesmo jeito)
  begin
    insert into public.ugc_roteiro_visualizacoes (roteiro_id) values (p_id);
  exception when others then
    null;
  end;

  return jsonb_build_object(
    'ok', true,
    'roteiro', jsonb_build_object(
      'marca', r.marca, 'produto', r.produto, 'campanha', r.campanha,
      'tipo_conteudo', r.tipo_conteudo, 'duracao_prevista', r.duracao_prevista,
      'conteudo', r.conteudo, 'marca_cor', r.marca_cor,
      'moodboard_imagens', r.moodboard_imagens, 'cores', r.cores, 'conceito', r.conceito,
      'direcao_cenario', r.direcao_cenario, 'direcao_luz', r.direcao_luz,
      'direcao_figurino', r.direcao_figurino, 'direcao_edicao', r.direcao_edicao,
      'formato_video', r.formato_video, 'formatos', to_jsonb(r.formatos), 'tags_conceito', r.tags_conceito,
      'ganchos', to_jsonb(r.ganchos), 'gancho_escolhido', r.gancho_escolhido,
      'modelo_blocos', r.modelo_blocos, 'status', r.status
    ),
    'cenas', v_cenas,
    'respostas', v_respostas,
    'respostas_ativas', (r.modelo_blocos and r.status is distinct from 'Entregue'),
    'criadora', v_criadora
  );
end;
$$;

-- Respostas da marca: escolher gancho, aprovar/desfazer aprovação de cena,
-- comentar ou sugerir texto numa cena. Só mexe nesse roteiro e só enquanto
-- ele estiver em blocos e não estiver "Entregue".
create or replace function public.roteiro_responder(
  p_id uuid,
  p_token uuid,
  p_tipo text,
  p_cena_id uuid default null,
  p_gancho int default null,
  p_texto text default null,
  p_autor text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_cena record;
  v_situacao text;
  v_texto text := trim(coalesce(p_texto, ''));
  v_autor text := nullif(left(trim(coalesce(p_autor, '')), 100), '');
  v_resposta jsonb;
  v_novo text;
  v_qtd int;
begin
  if p_tipo is null or p_tipo not in ('gancho', 'aprovar', 'desaprovar', 'comentario', 'sugestao') then
    return jsonb_build_object('ok', false, 'error', 'pedido inválido');
  end if;

  select share_token, share_expira_em, modelo_blocos, ganchos, gancho_escolhido, status
    into r
  from public.ugc_roteiros
  where id = p_id
  for update;

  if not found or p_token is null or r.share_token is distinct from p_token then
    return jsonb_build_object('ok', false, 'error', 'link inválido');
  end if;
  if r.share_expira_em is not null and r.share_expira_em < now() then
    return jsonb_build_object('ok', false, 'error', 'link expirado');
  end if;
  if not coalesce(r.modelo_blocos, false) or r.status = 'Entregue' then
    return jsonb_build_object('ok', false, 'error', 'este roteiro não recebe mais respostas');
  end if;

  if p_tipo = 'gancho' then
    if p_gancho is not null and not (p_gancho between 0 and 2 and coalesce(trim(r.ganchos[p_gancho + 1]), '') <> '') then
      return jsonb_build_object('ok', false, 'error', 'gancho inválido');
    end if;
    update public.ugc_roteiros set gancho_escolhido = p_gancho where id = p_id;
    if p_gancho is not null and p_gancho is distinct from r.gancho_escolhido then
      perform public.ugc_roteiro_marcar_novidade(p_id, 'gancho');
    end if;
    return jsonb_build_object('ok', true, 'gancho', p_gancho);
  end if;

  select id, status_marca into v_cena
  from public.ugc_roteiro_cenas
  where id = p_cena_id and roteiro_id = p_id;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'cena não encontrada');
  end if;

  v_situacao := v_cena.status_marca;
  if p_tipo = 'aprovar' then
    v_situacao := 'aprovada';
  elsif p_tipo = 'desaprovar' then
    if v_cena.status_marca = 'aprovada' then v_situacao := null; end if;
  else
    if v_texto = '' then
      return jsonb_build_object('ok', false, 'error', 'mensagem vazia');
    end if;
    if char_length(v_texto) > 2000 then
      return jsonb_build_object('ok', false, 'error', 'mensagem muito longa');
    end if;
    select count(*) into v_qtd from public.ugc_roteiro_respostas where roteiro_id = p_id;
    if v_qtd >= 200 then
      return jsonb_build_object('ok', false, 'error', 'limite de respostas atingido');
    end if;
    insert into public.ugc_roteiro_respostas (roteiro_id, cena_id, tipo, texto, autor)
    values (p_id, p_cena_id, p_tipo, v_texto, v_autor)
    returning jsonb_build_object('cena_id', cena_id, 'tipo', tipo, 'texto', texto, 'autor', autor, 'created_at', created_at)
      into v_resposta;
    v_situacao := 'ajuste';
  end if;

  update public.ugc_roteiro_cenas set status_marca = v_situacao where id = p_cena_id and roteiro_id = p_id;
  v_novo := public.ugc_recalcular_status_roteiro(p_id);

  if v_resposta is not null then
    perform public.ugc_roteiro_marcar_novidade(p_id, 'comentario');
  elsif v_novo = 'Aprovado' and r.status is distinct from 'Aprovado' then
    perform public.ugc_roteiro_marcar_novidade(p_id, 'aprovado');
  end if;

  return jsonb_build_object('ok', true, 'situacao', v_situacao, 'resposta', v_resposta);
end;
$$;

-- Comentário geral no fim da ficha (mesmas regras de escrita).
create or replace function public.roteiro_comentar(p_id uuid, p_token uuid, p_mensagem text, p_autor text default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_msg text := trim(coalesce(p_mensagem, ''));
  v_qtd int;
begin
  select share_token, share_expira_em, modelo_blocos, status into r
  from public.ugc_roteiros where id = p_id;

  if not found or p_token is null or r.share_token is distinct from p_token then
    return jsonb_build_object('ok', false, 'error', 'link inválido');
  end if;
  if r.share_expira_em is not null and r.share_expira_em < now() then
    return jsonb_build_object('ok', false, 'error', 'link expirado');
  end if;
  if not coalesce(r.modelo_blocos, false) or r.status = 'Entregue' then
    return jsonb_build_object('ok', false, 'error', 'este roteiro não recebe mais respostas');
  end if;
  if v_msg = '' then
    return jsonb_build_object('ok', false, 'error', 'mensagem vazia');
  end if;
  if char_length(v_msg) > 2000 then
    return jsonb_build_object('ok', false, 'error', 'mensagem muito longa');
  end if;
  select count(*) into v_qtd from public.ugc_roteiro_comentarios where roteiro_id = p_id;
  if v_qtd >= 200 then
    return jsonb_build_object('ok', false, 'error', 'limite de comentários atingido');
  end if;

  insert into public.ugc_roteiro_comentarios (roteiro_id, autor, mensagem)
  values (p_id, nullif(left(trim(coalesce(p_autor, '')), 100), ''), v_msg);
  perform public.ugc_roteiro_marcar_novidade(p_id, 'comentario');
  return jsonb_build_object('ok', true);
end;
$$;

revoke execute on function public.roteiro_publico(uuid, uuid) from public;
revoke execute on function public.roteiro_responder(uuid, uuid, text, uuid, int, text, text) from public;
revoke execute on function public.roteiro_comentar(uuid, uuid, text, text) from public;
grant execute on function public.roteiro_publico(uuid, uuid) to anon, authenticated;
grant execute on function public.roteiro_responder(uuid, uuid, text, uuid, int, text, text) to anon, authenticated;
grant execute on function public.roteiro_comentar(uuid, uuid, text, text) to anon, authenticated;

commit;

select 'Banco do Painel Creator da Beatriz instalado.' as resultado;
