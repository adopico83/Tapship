-- Pruebas de la migración de la Fase 1. Se ejecutan contra una base vacía:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/*.sql -f supabase/tests/fase1_test.sql
-- Todo va dentro de una transacción que se deshace al final.
begin;

do $$
declare
  v_card uuid;
  v_res jsonb;
begin
  insert into cards (title, body, options)
  values ('Prueba', 'Texto', '[{"id":"approve","label":"Aprobar"},{"id":"reject","label":"Rechazar"}]')
  returning id into v_card;

  -- Opción que no existe: no guarda nada
  v_res := decide_card(v_card, 'merge', 'dev-token');
  assert v_res ->> 'result' = 'invalid_option', 'opción inválida: ' || v_res;
  assert (select count(*) from decisions) = 0, 'no debía guardar decisión';

  -- Tarjeta que no existe
  v_res := decide_card(gen_random_uuid(), 'approve', 'dev-token');
  assert v_res ->> 'result' = 'not_found', 'no encontrada: ' || v_res;

  -- Decisión buena
  v_res := decide_card(v_card, 'approve', 'dev-token');
  assert v_res ->> 'result' = 'ok', 'ok: ' || v_res;
  assert (select status from cards where id = v_card) = 'decided', 'la tarjeta debía quedar decidida';
  assert (select count(*) from audit_log where card_id = v_card and event = 'card_decided') = 1,
    'debía apuntarse en audit_log';

  -- Segunda decisión sobre la misma tarjeta
  v_res := decide_card(v_card, 'reject', 'dev-token');
  assert v_res ->> 'result' = 'not_pending', 'doble decisión: ' || v_res;
  assert (select count(*) from decisions where card_id = v_card) = 1, 'solo una decisión';

  -- Tarjeta caducada
  insert into cards (title, options, expires_at)
  values ('Vieja', '[{"id":"approve","label":"Aprobar"}]', now() - interval '1 minute')
  returning id into v_card;
  v_res := decide_card(v_card, 'approve', 'dev-token');
  assert v_res ->> 'result' = 'not_pending', 'caducada: ' || v_res;

  -- Límites de la tabla
  begin
    insert into cards (title, options) values (repeat('x', 41), '[{"id":"a","label":"A"}]');
    assert false, 'título de 41 caracteres no debía entrar';
  exception when check_violation then null;
  end;
  begin
    insert into cards (title, options) values ('Sin opciones', '[]');
    assert false, 'tarjeta sin opciones no debía entrar';
  exception when check_violation then null;
  end;

  -- audit_log solo crece
  begin
    update audit_log set event = 'cambiado';
    assert false, 'UPDATE en audit_log no debía funcionar';
  exception when raise_exception then null;
  end;
  begin
    delete from audit_log;
    assert false, 'DELETE en audit_log no debía funcionar';
  exception when raise_exception then null;
  end;

  raise notice 'fase1_test: todo bien';
end;
$$;

rollback;
