-- 80 · Reporte Gerencial, parte física: cumplimiento de metas, rezagos y cobertura por mes, con lo validado por UPO en Seguimiento físico (SM1 y SM4)
-- Solo lee. OPP y las jefaturas ven toda la entidad; los demás roles, el centro de costo elegido. No incluye ejecución financiera (SIAF).
-- Cada ficha validada conserva su meta: si después se reprograma, los meses anteriores no cambian.
-- Requiere 78. Se puede volver a ejecutar. Si se reejecutan 76 o 78, ejecutar 80 después.
begin;
set local lock_timeout = '4s';

create or replace function poi.sm_accion(rol_poi text, accion text) returns boolean language sql immutable set search_path to 'pg_catalog' as $f$
  select coalesce((accion in ('seguimientoFisico', 'reprogramacionFisica', 'reporteGerencial') and rol_poi in ('UNIDAD', 'JEFE_UO', 'SEC_UP', 'SEC_UPO', 'ASIS_UP', 'ASIS_UPO', 'JEFE_UP', 'JEFE_UPO', 'JEFE_OPP'))
    or (accion = 'bandejaFisica' and rol_poi in ('UNIDAD', 'JEFE_UO', 'SEC_UPO', 'ASIS_UPO', 'JEFE_UPO', 'JEFE_OPP')), false)
$f$;

create or replace function poi.reporte_gerencial(s jsonb, rol_poi text, v_cc text, per0 int, p jsonb) returns jsonb language plpgsql stable set search_path to 'pg_catalog' as $f$
declare rol text := poi.contribucion_rol(s, rol_poi); per int := coalesce(per0, poi.per_activo()); todo boolean := coalesce(p ->> 'institucional', '') = 'true'; m int; filas jsonb; serie jsonb; hoy date := (now() at time zone 'America/Lima')::date;
begin
  if rol = '' then perform poi.falla('Tu rol no permite esta operación.'); end if;
  if not exists (select 1 from poi.periodo x where x.anio_ini = per) then perform poi.falla('Periodo no disponible.'); end if;
  if todo and rol not in ('ADMIN', 'JEFE_OPP', 'JEFE_UPO', 'JEFE_UP') then perform poi.falla('El reporte de toda la entidad corresponde a OPP y a sus jefaturas.'); end if;
  if not todo and coalesce(v_cc, '') = '' then perform poi.falla('Selecciona un centro de costo.'); end if;
  if coalesce(p ->> 'mes', '') = '' then -- el último mes que OPP abrió; si no hay, el mes en curso
    m := coalesce((select max(c.mes) from poi.sm_corte c where c.periodo = per), case when extract(year from hoy) > per then 12 when extract(year from hoy) < per then 1 else extract(month from hoy)::int end);
  elsif p ->> 'mes' ~ '^([1-9]|1[0-2])$' then m := (p ->> 'mes')::int;
  else perform poi.falla('Selecciona un mes válido.'); end if;

  with e as (select b.centro_costo cc, coalesce(nullif(b.aoi_codigo, ''), b.id_ao) k, min(b.orden) o from poi.ao b where b.periodo = per and (todo or b.centro_costo = v_cc) group by 1, 2),
  x as (select e.*, f.estado, f.total, f.sustento, f.medidas, case when f.estado in ('REMITIDO', 'SUBSANADO', 'VALIDADO') then f.nodos else poi.sm_nodos(per, e.cc, e.k) end nod,
               (a.nodos -> 0 -> 'm' ->> (m - 2))::numeric ma, (a.total ->> 'a')::numeric ea, ac.ms, ac.es
          from e left join poi.sm_ficha f on f.periodo = per and f.mes = m and f.cc = e.cc and f.aoi = e.k
          left join poi.sm_ficha a on m > 1 and a.periodo = per and a.mes = m - 1 and a.cc = e.cc and a.aoi = e.k and a.estado = 'VALIDADO'
          -- Acumulado al mes: solo si todos los meses están validados. Las metas que no se acumulan usan el mayor valor
          left join lateral (select case when count(*) = m then case when coalesce((f.nodos -> 0 ->> 'acum')::boolean, true) then sum(g.me) else max(g.me) end end ms,
                                    case when count(g.ej) = m then case when coalesce((f.nodos -> 0 ->> 'acum')::boolean, true) then sum(g.ej) else max(g.ej) end end es
                               from (select (y.nodos -> 0 -> 'm' ->> (y.mes - 1))::numeric me, (y.total ->> 'a')::numeric ej from poi.sm_ficha y
                                      where y.periodo = per and y.cc = e.cc and y.aoi = e.k and y.mes <= m and y.estado = 'VALIDADO') g) ac on f.estado = 'VALIDADO'),
  z as (select x.*, (nod -> 0 -> 'm' ->> (m - 1))::numeric meta, case when estado = 'VALIDADO' then (total ->> 'a')::numeric end eje from x)
  select coalesce(jsonb_agg(jsonb_build_object('cc', cc, 'aoi', k, 'nom', nod -> 0 ->> 'nom', 'um', nod -> 0 ->> 'um', 'estado', estado, 'meta', meta, 'eje', eje, 'meta_ant', ma, 'eje_ant', ea, 'meta_ac', ms, 'eje_ac', es)
      || case when meta > 0 and eje < meta then jsonb_build_object('sustento', sustento, 'medidas', medidas) else '{}' end order by cc, o, k), '[]') into filas from z;

  with e as (select distinct b.centro_costo cc, coalesce(nullif(b.aoi_codigo, ''), b.id_ao) k from poi.ao b where b.periodo = per and (todo or b.centro_costo = v_cc)),
  q as (select i, count(*) n, count(f.aoi) val, count(*) filter (where v.meta > 0 and v.eje is not null) med, count(*) filter (where v.meta > 0 and v.eje >= v.meta) cum
          from generate_series(1, m) i cross join e left join poi.sm_ficha f on f.periodo = per and f.mes = i and f.cc = e.cc and f.aoi = e.k and f.estado = 'VALIDADO'
          left join lateral (select (f.nodos -> 0 -> 'm' ->> (i - 1))::numeric meta, (f.total ->> 'a')::numeric eje) v on true group by i)
  select coalesce(jsonb_agg(jsonb_build_object('m', i, 'n', n, 'val', val, 'med', med, 'cum', cum, 'hubo', exists (select 1 from poi.sm_corte c where c.periodo = per and c.mes = i)) order by i), '[]') into serie from q;

  return jsonb_build_object('ok', true, 'periodo', per, 'mes', m, 'ambito', case when not todo then v_cc end, 'filas', filas, 'serie', serie,
    'registro', coalesce((select case when c.abierto then 'ABIERTO' else 'CERRADO' end from poi.sm_corte c where c.periodo = per and c.mes = m), 'SIN_ABRIR'), 'leido', to_char(now() at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'));
end $f$;

do $p$
declare r text; f text;
begin
  foreach f in array array['sm_accion(text, text)', 'reporte_gerencial(jsonb, text, text, int, jsonb)'] loop
    execute 'revoke all on function poi.' || f || ' from public';
    for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.%s from %I', f, r); end loop;
  end loop;
end $p$;

do $x$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); k int;
  a text[] := array['''sm'', true, ''sm2'', true,', '    when ''bandejaFisica'' then return poi.sm_bandeja(s, rol_poi, perfil, cc, per);'];
  b text[] := array['''ger'', true, ' || a[1], a[2] || chr(10) || '    when ''reporteGerencial'' then return poi.reporte_gerencial(s, rol_poi, cc, per, p);'];
begin
  if position('poi.reporte_gerencial(' in d) > 0 then return; end if;
  for k in 1 .. 2 loop
    if length(d) - length(replace(d, a[k], '')) <> length(a[k]) then raise exception 'poi_api: no coincide la línea %', k; end if;
    d := replace(d, a[k], b[k]);
  end loop;
  execute d;
end $x$;
commit;
