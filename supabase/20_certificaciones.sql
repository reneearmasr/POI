-- 20 · Certificaciones solicitadas (Bandeja) y código estable de los recursos del PA 3
--   · poi.pm3_recurso.num: número del recurso dentro de su tarea (código sec_func.tarea.num, ej. 0067.1.24).
--     Viene del PA 3 al importar; si falta, se asigna el siguiente de la tarea (trigger).
--   · poi.cert / poi.cert_item: solicitud de certificación con el formato de la UP (ítem, meta, tarea, recurso,
--     fuente, clasificador, ítem SIGA, órgano, objeto, armadas, plazo, datos del locador y valor de la cuantía).
--   · Control: lo solicitado de cada recurso (enviado + aprobado) no puede superar lo programado en el PA 3 del año 1.
--   · Acciones: enviarCert (área), resolverCert (OPP). Los datos llegan con `datos` (cert / cert_bandeja).
-- Ejecutar después de 19; re-ejecutable.

alter table poi.pm3_recurso add column if not exists num int;

create or replace function poi.pm3_num() returns trigger language plpgsql as $$
begin
  if new.num is null or (tg_op = 'UPDATE' and new.codigo_tarea is distinct from old.codigo_tarea and new.num is not distinct from old.num) then
    select coalesce(max(x.num), 0) + 1 into new.num from poi.pm3_recurso x
     where x.id_ao = new.id_ao and x.codigo_tarea = new.codigo_tarea and x.id_rec <> new.id_rec;
  end if;
  return new;
end $$;
drop trigger if exists pm3_num on poi.pm3_recurso;
create trigger pm3_num before insert or update on poi.pm3_recurso for each row execute function poi.pm3_num();

create table if not exists poi.cert (
  id serial primary key,
  numero text unique,
  periodo int not null,
  centro_costo text not null,
  asunto text,
  estado text not null default 'ENVIADO',
  solicitante text,
  registrado timestamptz not null default now(),
  observacion text,
  resuelto timestamptz,
  resuelto_por text
);
create table if not exists poi.cert_item (
  id serial primary key,
  cert_id int not null references poi.cert(id) on delete cascade,
  item int,
  id_ao text, id_rec text,
  sec_func text, tarea text, tarea_nombre text, recurso text, recurso_nombre text,
  fuente text, rubro text, clasificador text,
  item_siga text, item_desc text, organo text, objeto text,
  armadas int, plazo int,
  nombre text, ruc text, telefono text, correo text, dni text,
  monto numeric(14,2) not null
);
create index if not exists cert_item_rec on poi.cert_item (id_rec);
alter table poi.cert enable row level security;
alter table poi.cert_item enable row level security;

-- Abreviatura de la fuente para el formato (1 R.O., 2 R.D.R., 3 R.O.O.C., 4 D. y T., 5 R.D.)
create or replace function poi.fuente_corta(ff text) returns text language sql immutable as $$
  select case left(coalesce(ff, ''), 1) when '1' then 'R.O.' when '2' then 'R.D.R.' when '3' then 'R.O.O.C.' when '4' then 'D. y T.' when '5' then 'R.D.' else coalesce(ff, '') end
$$;

create or replace function poi.enviar_cert(s jsonb, cc text, p jsonb) returns jsonb
language plpgsql as $$
declare
  per int := poi.per_activo(); v_id int; v_num text; e jsonb; i int := 0; rec poi.pm3_recurso; a poi.ao; t poi.pm2_tarea; v_ff text;
  m numeric; dni text; ruc text; errs text[] := '{}'; tot numeric := 0;
begin
  if coalesce(cc, '') = '' then perform poi.falla('Selecciona un centro de costo.'); end if;
  if jsonb_typeof(p -> 'items') <> 'array' or jsonb_array_length(p -> 'items') = 0 then perform poi.falla('Agrega al menos una línea a la solicitud.'); end if;
  if jsonb_array_length(p -> 'items') > 500 then perform poi.falla('Máximo 500 líneas por solicitud.'); end if;
  insert into poi.cert (periodo, centro_costo, asunto, solicitante) values (per, cc, poi.t(p ->> 'asunto', 300), s ->> 'u') returning id into v_id;
  for e in select value from jsonb_array_elements(p -> 'items') loop
    i := i + 1;
    select * into rec from poi.pm3_recurso where id_rec = poi.t(e ->> 'id_rec');
    if not found or rec.centro_costo <> cc or rec.periodo <> per then errs := errs || ('Línea ' || i || ': el recurso no pertenece a ' || cc || '.'); continue; end if;
    if rec.estado is distinct from 'ACTIVA' then errs := errs || ('Línea ' || i || ': el recurso es propuesta no priorizada; no se puede certificar.'); continue; end if;
    m := case when coalesce(e ->> 'monto', '') ~ '^\d+(\.\d+)?$' then round((e ->> 'monto')::numeric, 2) end;
    if m is null or m <= 0 then errs := errs || ('Línea ' || i || ': el valor de la cuantía debe ser mayor que 0.'); continue; end if;
    dni := regexp_replace(coalesce(e ->> 'dni', ''), '\s', '', 'g'); ruc := regexp_replace(coalesce(e ->> 'ruc', ''), '\s', '', 'g');
    if dni <> '' and dni !~ '^\d{8}$' then errs := errs || ('Línea ' || i || ': el DNI debe tener 8 dígitos.'); end if;
    if ruc <> '' and ruc !~ '^\d{11}$' then errs := errs || ('Línea ' || i || ': el RUC debe tener 11 dígitos.'); end if;
    select * into a from poi.ao where id_ao = rec.id_ao;
    select * into t from poi.pm2_tarea where id_ao = rec.id_ao and codigo = rec.codigo_tarea and coalesce(estado, 'ACTIVA') <> 'ELIMINADA' limit 1;
    select ff into v_ff from poi.partida where llave = rec.llave;
    insert into poi.cert_item (cert_id, item, id_ao, id_rec, sec_func, tarea, tarea_nombre, recurso, recurso_nombre, fuente, rubro, clasificador,
                               item_siga, item_desc, organo, objeto, armadas, plazo, nombre, ruc, telefono, correo, dni, monto)
    values (v_id, i, rec.id_ao, rec.id_rec, coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')),
            coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')) || '.' || rec.codigo_tarea, coalesce(t.nombre, ''),
            coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')) || '.' || rec.codigo_tarea || '.' || coalesce(rec.num::text, '?'), rec.recurso,
            poi.fuente_corta(coalesce(v_ff, rec.ff)), lpad(coalesce(rec.rubro, ''), 2, '0'), rec.clasificador,
            coalesce(nullif(poi.t(e ->> 'item_siga', 20), ''), rec.item_codigo), poi.t(e ->> 'item_desc', 300), poi.t(e ->> 'organo', 200), poi.t(e ->> 'objeto', 1000),
            case when coalesce(e ->> 'armadas', '') ~ '^\d+$' then (e ->> 'armadas')::int end, case when coalesce(e ->> 'plazo', '') ~ '^\d+$' then (e ->> 'plazo')::int end,
            upper(poi.t(e ->> 'nombre', 200)), nullif(ruc, ''), poi.t(e ->> 'telefono', 30), lower(poi.t(e ->> 'correo', 120)), nullif(dni, ''), m);
    tot := tot + m;
  end loop;
  -- Saldo por recurso: programado del año 1 menos lo ya solicitado (enviado o aprobado)
  select errs || coalesce(array_agg('Recurso ' || x.recurso || ' (' || x.recurso_nombre || '): se pide S/ ' || to_char(x.pide, 'FM999,999,999,990.00')
                                    || ' y el saldo por certificar es S/ ' || to_char(x.saldo, 'FM999,999,999,990.00') || '.'), '{}')
    into errs
    from (select ci.id_rec, min(ci.recurso) recurso, min(ci.recurso_nombre) recurso_nombre, sum(ci.monto) pide,
                 coalesce(max(r.total_a1), 0) - coalesce((select sum(o.monto) from poi.cert_item o join poi.cert c on c.id = o.cert_id
                                                           where o.id_rec = ci.id_rec and c.id <> v_id and c.estado in ('ENVIADO', 'APROBADO')), 0) saldo
            from poi.cert_item ci left join poi.pm3_recurso r on r.id_rec = ci.id_rec
           where ci.cert_id = v_id group by ci.id_rec) x
   where x.pide > x.saldo;
  if array_length(errs, 1) > 0 then
    delete from poi.cert where id = v_id;
    return jsonb_build_object('ok', false, 'error', 'La solicitud tiene observaciones; no se envió.', 'detalle', to_jsonb(errs));
  end if;
  v_num := 'CERT-' || per || '-' || lpad((select count(*) from poi.cert where periodo = per and numero is not null)::int + 1 || '', 4, '0');
  update poi.cert set numero = v_num where id = v_id;
  perform poi.hist_evento(s ->> 'u', 'enviarCert', cc, per, 'Envió la solicitud de certificación ' || v_num || ' por S/ ' || to_char(tot, 'FM999,999,999,990.00'));
  return jsonb_build_object('ok', true, 'numero', v_num, 'total', tot, 'lineas', i);
end $$;

create or replace function poi.resolver_cert(s jsonb, p jsonb) returns jsonb
language plpgsql as $$
declare c poi.cert; est text := upper(poi.t(p ->> 'estado', 20));
begin
  if s ->> 'r' <> 'OPP' then perform poi.falla('Solo OPP puede resolver certificaciones.'); end if;
  if est not in ('APROBADO', 'OBSERVADO') then perform poi.falla('Estado no válido.'); end if;
  select * into c from poi.cert where numero = poi.t(p ->> 'numero', 30);
  if not found then perform poi.falla('No existe la solicitud.'); end if;
  if c.estado <> 'ENVIADO' then perform poi.falla('La solicitud ' || c.numero || ' ya está ' || lower(c.estado) || '.'); end if;
  if est = 'OBSERVADO' and poi.t(p ->> 'observacion', 1000) = '' then perform poi.falla('Escribe la observación para el área.'); end if;
  update poi.cert set estado = est, observacion = nullif(poi.t(p ->> 'observacion', 1000), ''), resuelto = now(), resuelto_por = s ->> 'u' where id = c.id;
  perform poi.hist_evento(s ->> 'u', 'resolverCert', c.centro_costo, c.periodo, (case est when 'APROBADO' then 'Aprobó' else 'Observó' end) || ' la certificación ' || c.numero);
  return jsonb_build_object('ok', true, 'numero', c.numero, 'estado', est);
end $$;

create or replace function poi.cert_json(w text, per int) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'numero', c.numero, 'cc', c.centro_costo, 'estado', c.estado, 'asunto', coalesce(c.asunto, ''), 'solicitante', coalesce(c.solicitante, ''),
           'fecha', to_char(c.registrado at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), 'observacion', coalesce(c.observacion, ''),
           'resuelto', coalesce(to_char(c.resuelto at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), ''), 'resuelto_por', coalesce(c.resuelto_por, ''),
           'total', (select coalesce(sum(i.monto), 0) from poi.cert_item i where i.cert_id = c.id),
           'items', (select coalesce(jsonb_agg(to_jsonb(i) - 'cert_id' - 'id' order by i.item), '[]') from poi.cert_item i where i.cert_id = c.id))
         order by c.registrado desc), '[]')
    from poi.cert c
   where c.periodo = per and c.numero is not null and (w = '*' or c.centro_costo = w)
$$;

-- Añade las certificaciones a la respuesta de `datos`
create or replace function poi.cert_ext(r jsonb, s jsonb, cc text, per int) returns jsonb
language plpgsql stable as $$
begin
  if coalesce((r ->> 'ok')::boolean, false) is false then return r; end if;
  per := coalesce((r -> 'periodo' ->> 'anio_ini')::int, per, poi.per_activo());
  if coalesce(cc, '') = '' then
    if s ->> 'r' = 'OPP' then return r || jsonb_build_object('cert_bandeja', poi.cert_json('*', per)); end if;
    return r;
  end if;
  return r || jsonb_build_object('cert', poi.cert_json(cc, per));
end $$;

do $do$ declare d text; begin
  -- guardar_ao: número del recurso (num) que viene del PA 3
  d := pg_get_functiondef('poi.guardar_ao'::regproc);
  if position('num int) on commit drop' in d) = 0 then
    d := replace(d, $q$concepto text) on commit drop$q$, $q$concepto text, num int) on commit drop$q$);
    d := replace(d, $q$else coalesce(ex.concepto, '') end);$q$, $q$else coalesce(ex.concepto, '') end, case when coalesce(e ->> 'num', '') ~ '^\d+$' then (e ->> 'num')::int else ex.num end);$q$);
    d := replace(d, $q$n_prevision, item_codigo, concepto,$q$, $q$n_prevision, item_codigo, concepto, num,$q$);
    d := replace(d, $q$prev, nullif(item, ''), nullif(concepto, ''),$q$, $q$prev, nullif(item, ''), nullif(concepto, ''), num,$q$);
    d := replace(d, $q$concepto = excluded.concepto,$q$, $q$concepto = excluded.concepto, num = excluded.num,$q$);
    if position('num = excluded.num' in d) = 0 or position('(e ->> ''num'')::int' in d) = 0 then raise exception 'guardar_ao: no se aplicó num'; end if;
    execute d;
  end if;
  -- datos_ext: num de cada recurso
  d := pg_get_functiondef('poi.datos_ext'::regproc);
  if position('''num'', x.num' in d) = 0 then
    d := replace(d, $q$'concepto', coalesce(x.concepto, ''))$q$, $q$'concepto', coalesce(x.concepto, ''), 'num', x.num)$q$);
    if position('''num'', x.num' in d) = 0 then raise exception 'datos_ext: no se aplicó num'; end if;
    execute d;
  end if;
  -- poi_api: acciones de certificación y datos con certificaciones
  d := pg_get_functiondef('public.poi_api'::regproc);
  if position('enviarCert' in d) = 0 then
    d := replace(d, $q$      return poi.datos_ext(r, cc, per);$q$, $q$      return poi.cert_ext(poi.datos_ext(r, cc, per), s, cc, per);$q$);
    d := replace(d, $q$    when 'usuarios'         then return poi.usuarios(s);$q$, $q$    when 'usuarios'         then return poi.usuarios(s);
    when 'enviarCert'       then return poi.enviar_cert(s, cc, p);
    when 'resolverCert'     then return poi.resolver_cert(s, p);$q$);
    d := replace(d, $q$if accion in ('guardarAO', 'guardarAOI', 'enviarNMP') and$q$, $q$if accion in ('guardarAO', 'guardarAOI', 'enviarNMP', 'enviarCert') and$q$);
    if position('poi.cert_ext(' in d) = 0 or position('enviarCert' in d) = 0 then raise exception 'poi_api: no se aplicó'; end if;
    execute d;
  end if;
end $do$;
