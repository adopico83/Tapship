-- Tapship · Fase 1: tarjetas, decisiones y registro.
-- Mínimo de docs/arquitectura.md. Las columnas de GitHub, emparejamiento y doble
-- confirmación llegarán en migraciones de la Fase 2.

create extension if not exists pgcrypto;

-- Tarjetas que ve el reloj
create table public.cards (
  id          uuid primary key default gen_random_uuid(),
  source      text not null default 'test' check (source in ('test', 'github', 'agent')),
  kind        text not null default 'question' check (kind in ('merge_pr', 'question', 'info')),
  title       text not null check (char_length(title) between 1 and 40),
  body        text not null default '' check (char_length(body) <= 240),
  -- [{ "id": "approve", "label": "Aprobar" }, ...] entre 1 y 4 opciones
  options     jsonb not null check (
                jsonb_typeof(options) = 'array'
                and jsonb_array_length(options) between 1 and 4
              ),
  urgency     text not null default 'normal' check (urgency in ('baja', 'normal', 'alta')),
  status      text not null default 'pending' check (
                status in ('pending', 'decided', 'expired', 'cancelled')
              ),
  expires_at  timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index cards_pending_idx on public.cards (created_at) where status = 'pending';

-- Lo que decidí en el reloj
create table public.decisions (
  id          uuid primary key default gen_random_uuid(),
  card_id     uuid not null references public.cards (id),
  option_id   text not null check (char_length(option_id) between 1 and 32),
  -- Quién decidió. En la Fase 1, 'dev-token'; en la Fase 2, el id del reloj emparejado.
  actor       text not null,
  created_at  timestamptz not null default now(),
  -- Una tarjeta solo se decide una vez
  constraint decisions_one_per_card unique (card_id)
);

-- Registro que solo crece
create table public.audit_log (
  id       bigint generated always as identity primary key,
  at       timestamptz not null default now(),
  actor    text not null check (actor in ('watch', 'github', 'agent', 'backend')),
  event    text not null,
  card_id  uuid references public.cards (id),
  payload  jsonb not null default '{}'::jsonb  -- sin tokens ni datos de salud
);

create function public.audit_log_append_only() returns trigger
language plpgsql as $$
begin
  raise exception 'audit_log solo admite INSERT';
end;
$$;

create trigger audit_log_no_update_delete
  before update or delete on public.audit_log
  for each row execute function public.audit_log_append_only();

create trigger audit_log_no_truncate
  before truncate on public.audit_log
  for each statement execute function public.audit_log_append_only();

-- RLS activado y sin políticas: solo el backend (service_role) entra.
alter table public.cards     enable row level security;
alter table public.decisions enable row level security;
alter table public.audit_log enable row level security;

-- Guarda una decisión de forma atómica: comprueba la tarjeta, la marca como decidida
-- y lo apunta en audit_log, todo en la misma transacción.
-- Devuelve {"result": "ok" | "not_found" | "not_pending" | "invalid_option", "decision_id": ...}
create function public.decide_card(p_card_id uuid, p_option_id text, p_actor text)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_card public.cards%rowtype;
  v_decision_id uuid;
begin
  select * into v_card from public.cards where id = p_card_id for update;

  if not found then
    return jsonb_build_object('result', 'not_found');
  end if;

  if v_card.status <> 'pending'
     or (v_card.expires_at is not null and v_card.expires_at <= now()) then
    return jsonb_build_object('result', 'not_pending');
  end if;

  if not exists (
    select 1 from jsonb_array_elements(v_card.options) as o where o ->> 'id' = p_option_id
  ) then
    return jsonb_build_object('result', 'invalid_option');
  end if;

  insert into public.decisions (card_id, option_id, actor)
  values (p_card_id, p_option_id, p_actor)
  returning id into v_decision_id;

  update public.cards set status = 'decided', updated_at = now() where id = p_card_id;

  insert into public.audit_log (actor, event, card_id, payload)
  values ('watch', 'card_decided', p_card_id,
          jsonb_build_object('option_id', p_option_id, 'decision_id', v_decision_id, 'via', p_actor));

  return jsonb_build_object('result', 'ok', 'decision_id', v_decision_id);
end;
$$;

-- Solo el backend puede llamarla
revoke all on function public.decide_card(uuid, text, text) from public;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke all on function public.decide_card(uuid, text, text) from anon, authenticated;
    grant execute on function public.decide_card(uuid, text, text) to service_role;
  end if;
end;
$$;
