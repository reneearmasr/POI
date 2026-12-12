-- =====================================================================
-- 25 · Altas de tareas y recursos sin aprobación de OPP (11/12/2026)
--   La creación de tareas (PA 2) y recursos (PA 3) la deciden las áreas
--   internamente: con el registro enviado o validado, el alta se aplica de
--   inmediato con poi.guardar_ao (mismas validaciones: códigos, tarea padre,
--   tope de la APM). Si un recurso supera la APM, no se registra: va por NMP.
--   poi.alta queda como registro (estado REGISTRADO) para el historial.
--   resolver_alta se mantiene solo por compatibilidad (no habrá ENVIADAS).
-- Se ejecuta después de 22_altas.sql. Re-ejecutable.
-- =====================================================================

do $$
declare c text;
begin
  select conname into c from pg_constraint
   where conrelid = 'poi.alta'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%estado%';
  if c is not null then execute format('alter table poi.alta drop constraint %I', c); end if;
  alter table poi.alta add constraint alta_estado_check
    check (estado in ('REGISTRADO', 'ENVIADO', 'OBSERVADO', 'APROBADO', 'RECHAZADO'));
end $$;

-- Aplica una fila ya validada (forma de pm2 / pm3) a la actividad con guardar_ao
create or replace function poi.aplicar_alta(s jsonb, cc text, v_id text, v_tipo text, o jsonb) returns jsonb
language plpgsql as $$
declare b jsonb; r jsonb; nid text;
begin
  b := poi.alta_payload(v_id);
  if v_tipo = 'TAREA' then
    -- La tarea padre conserva su meta (valor propio): el alta no cambia metas que ya existen; eso va por NMP
    b := jsonb_set(b, '{pm2}', coalesce((select jsonb_agg(case when e ->> 'codigo' = poi.padre(o ->> 'codigo') then e || '{"propio": true}' else e end)
                                  from jsonb_array_elements(b -> 'pm2') e), '[]') || jsonb_build_array(o));
  else
    b := jsonb_set(b, '{pm3}', (b -> 'pm3') || jsonb_build_array(o));
  end if;
  r := poi.guardar_ao(s, cc, b);   -- si supera la APM o algo no cuadra, falla y no se registra
  if v_tipo = 'TAREA' then
    select id_tarea into nid from poi.pm2_tarea where id_ao = v_id and codigo = o ->> 'codigo' and estado = 'ACTIVA' limit 1;
  else
    select id_rec into nid from poi.pm3_recurso where id_ao = v_id and estado = 'ACTIVA' and recurso = o ->> 'nombre'
     order by substring(id_rec from '-R(\d+)$')::int desc limit 1;
  end if;
  return jsonb_build_object('id', nid, 'avisos', coalesce(r -> 'avisos', '[]'));
end $$;

-- Área: registra la tarea o el recurso y entra de inmediato al PA
create or replace function poi.enviar_alta(s jsonb, cc text, p jsonb) returns jsonb
language plpgsql as $$
declare a poi.ao; v_tipo text := upper(poi.t(p ->> 'tipo', 10)); est text; o jsonb; ap jsonb; n int; v_num text;
begin
  if s ->> 'r' = 'OPP' then perform poi.falla('OPP edita el PA 2 y el PA 3 directamente: las altas son para las áreas.'); end if;
  if v_tipo not in ('TAREA', 'RECURSO') then perform poi.falla('Tipo de alta no válido.'); end if;
  select * into a from poi.ao where id_ao = poi.t(p ->> 'id_ao');
  if not found or a.centro_costo <> cc then perform poi.falla('La actividad no pertenece a tu centro de costo.'); end if;
  if (select estado from poi.periodo where anio_ini = a.periodo) <> 'ACTIVO' then
    perform poi.falla('El periodo ' || a.periodo || '–' || (a.periodo + 2) || ' está cerrado: solo se puede consultar.');
  end if;
  est := poi.registro_estado(a.periodo, cc);
  if est in ('EN REGISTRO', 'OBSERVADO') then
    perform poi.falla(case est when 'EN REGISTRO' then 'Tu registro aún no se envía a OPP' else 'Tu registro está observado' end
                      || ': agrega la fila directamente en el PA y guarda la actividad.');
  end if;
  if est = 'CERRADO' then perform poi.falla('Tu registro está cerrado: pide a OPP que lo habilite.'); end if;

  o := poi.alta_fila(a, v_tipo, coalesce(p -> 'fila', '{}'), null);
  ap := poi.aplicar_alta(s, cc, a.id_ao, v_tipo, o);

  select count(*) + 1 into n from poi.alta where periodo = a.periodo;
  v_num := 'ALT-' || a.periodo || '-' || lpad(n::text, 4, '0');
  while exists (select 1 from poi.alta where numero = v_num) loop n := n + 1; v_num := 'ALT-' || a.periodo || '-' || lpad(n::text, 4, '0'); end loop;
  insert into poi.alta (numero, periodo, centro_costo, id_ao, tipo, estado, fila, sustento, solicitante, resuelto, resuelto_por, aplicado_id)
  values (v_num, a.periodo, cc, a.id_ao, v_tipo, 'REGISTRADO', o, nullif(poi.t(p ->> 'sustento', 2000), ''), s ->> 'u', now(), s ->> 'u', ap ->> 'id');

  perform poi.hist_evento(s ->> 'u', 'enviarAlta', cc, a.periodo,
    'Registró el alta ' || v_num || ' (' || lower(v_tipo) || ' «' || coalesce(o ->> 'codigo', o ->> 'nombre') || '» en ' || a.id_ao || ')');
  return jsonb_build_object('ok', true, 'numero', v_num, 'id', ap ->> 'id', 'avisos', ap -> 'avisos');
end $$;
