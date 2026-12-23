-- 50. Correcciones de las pruebas con todas las áreas (23/12/2026)
-- a) Dos NMP aprobadas a la vez ya no repiten la versión del POI.
-- b) La fila de la meta del PA 2 sigue a las tareas representativas cuando cambian por NMP o en pantalla.
-- c) No se puede guardar un recurso por debajo de lo certificado o en trámite.
-- d) Una página abierta antes de un cambio ya no lo borra al guardar: pide recargar.
-- e) El PEI reconoce el código de la AEI con o sin el prefijo "AEI.".
-- f) El historial muestra el total anual y nombres entendibles.
-- g) Buscar en el historial (por ejemplo, un N° de NMP) muestra todo lo que se guardó junto con lo encontrado.
-- Se puede volver a ejecutar.
create or replace function poi.fila_meta(pa numeric[], antes numeric[], despues numeric[]) returns numeric[] language sql immutable as $f$
  select case when pa is null or antes is not distinct from despues then pa
              when coalesce((select sum(v) from unnest(pa) v), 0) = 0 then despues -- la fila vino vacía en el formato
              else (select array_agg(greatest(0, round(coalesce(pa[k], 0) + coalesce(despues[k], 0) - coalesce(antes[k], 0), 2)) order by k) from generate_series(1, 12) k) end
$f$;
revoke all on function poi.fila_meta(numeric[], numeric[], numeric[]) from public, anon, authenticated;
do $m$
declare d text; x text[];
begin
  -- a, b) resolver_nmp
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'resolver_nmp';
  if position('fila_meta' in d) = 0 then
    foreach x slice 1 in array array[
      [$q$  select min(periodo) into per from poi.nmp where numero = v_num$q$, $q$  perform pg_advisory_xact_lock(2027001); -- una aprobación a la vez
  select min(periodo) into per from poi.nmp where numero = v_num$q$],
      [$q$    update poi.ao a set meta_a1 = (select round($q$, $q$    update poi.ao a set pa_m = poi.fila_meta(a.pa_m, z.ma, z.md), actualizado = now(), actualizado_por = s ->> 'u'
      from (select f.id_ao, array_agg(f.ma order by f.k) ma, array_agg(f.md order by f.k) md
              from (select q.id_ao, k, sum(q.antes[k]) ma, sum(q.despues[k]) md from poi.nmp_fisica q cross join generate_series(1, 12) k
                     where q.numero = v_num and q.repr and q.codigo !~ '\.' group by q.id_ao, k) f group by f.id_ao) z
     where a.id_ao = z.id_ao and a.pa_propio;
    update poi.ao a set meta_a1 = case when a.pa_propio and a.pa_m is not null then poi.tot(a.pa_m, coalesce(a.pa_acum, true)) else (select round($q$],
      [$q$t.repr and t.codigo !~ '\.'),$q$, $q$t.repr and t.codigo !~ '\.') end,$q$]] loop
      if position(x[1] in d) = 0 then raise exception 'resolver_nmp: %', x[1]; end if; d := replace(d, x[1], x[2]);
    end loop;
    execute d;
  end if;
  -- b) enviar_nmp: meta después
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'enviar_nmp';
  if position('fila_meta' in d) = 0 then
    x := array[$q$         coalesce((select trim_scale(round(sum(poi.tot(f.despues, f.acum)), 2))::text$q$, $q$         coalesce((select trim_scale(poi.tot(poi.fila_meta(a.pa_m, array_agg(f.ma order by f.k), array_agg(f.md order by f.k)), coalesce(a.pa_acum, true)))::text
                     from (select k, sum(q.antes[k]) ma, sum(q.despues[k]) md from _nf q cross join generate_series(1, 12) k
                            where q.id_ao = p.id_ao and q.repr and q.prof = 1 group by k) f where a.pa_propio and a.pa_m is not null having count(*) > 0),
                  (select trim_scale(round(sum(poi.tot(f.despues, f.acum)), 2))::text$q$];
    if position(x[1] in d) = 0 then raise exception 'enviar_nmp'; end if; execute replace(d, x[1], x[2]);
  end if;
  -- b, c, d) guardar_ao
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'guardar_ao';
  if position('fila_meta' in d) = 0 then
    foreach x slice 1 in array array[
      [$q$  if poi.t(p1 ->> 'nombre_ao') = '' then$q$, $q$  if poi.t(b ->> 'leido') <> '' and greatest((select max(actualizado) from poi.pm2_tarea where id_ao = v_id), (select max(actualizado) from poi.pm3_recurso where id_ao = v_id)) > (b ->> 'leido')::timestamptz then
    perform poi.falla('Esta actividad cambió después de que abriste la página (por una NMP aprobada u otro usuario). Recarga la página para ver lo vigente y vuelve a hacer tu cambio.');
  end if;
  if poi.t(p1 ->> 'nombre_ao') = '' then$q$],
      [$q$  for k in 1..3 loop
    select round(coalesce(sum(poi.tot($q$, $q$  if v_origen = 'Portal' and a.pa_propio and a.pa_m is not null then
    -- la fila de la meta sigue a las tareas representativas que ya lo eran
    select poi.fila_meta(a.pa_m, array_agg(z.ma order by z.i), array_agg(z.md order by z.i)) into a.pa_m
      from (select i, sum(coalesce(q.m_a1[i], 0)) ma, sum(coalesce(t.m1[i], 0)) md from _t t join poi.pm2_tarea q on q.id_tarea = t.id cross join generate_series(1, 12) i
             where not t.elim and t.repr and t.prof = 1 and q.repr and q.codigo !~ '\.' and q.estado <> 'ELIMINADA' group by i) z having count(*) > 0;
    if not found or a.pa_m is null then select pa_m into a.pa_m from poi.ao where id_ao = v_id; end if;
  end if;
  for k in 1..3 loop
    select round(coalesce(sum(poi.tot($q$],
      [$q$meta_a1 = a.meta_a1,$q$, $q$pa_m = a.pa_m, meta_a1 = a.meta_a1,$q$],
      [$q$  select count(*), coalesce(sum(poi.suma(m1)), 0) into ndem, mdem$q$, $q$  for r in select q.recurso, c.mto, coalesce((select poi.suma(z.m1) from _r z where z.id = q.id_rec and not z.elim and not z.dem), 0) queda
             from poi.pm3_recurso q cross join lateral (select sum(ci.monto) mto from poi.cert_item ci join poi.cert ce on ce.id = ci.cert_id
                    where ci.id_rec = q.id_rec and (ce.estado = 'APROBADO' or (ce.estado in ('POR DERIVAR', 'ENVIADO') and ci.monto > 0))) c
            where q.id_ao = v_id and c.mto > 0 loop
    if r.mto > r.queda then perform poi.falla('El recurso "' || r.recurso || '" tiene S/ ' || poi.fmt(r.mto) || ' certificado o en trámite; no puede quedar en S/ ' || poi.fmt(r.queda) || '.'); end if;
  end loop;
  select count(*), coalesce(sum(poi.suma(m1)), 0) into ndem, mdem$q$]] loop
      if position(x[1] in d) = 0 then raise exception 'guardar_ao: %', x[1]; end if; d := replace(d, x[1], x[2]);
    end loop;
    execute d;
  end if;
  -- d) datos devuelve la hora de lectura
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('''leido''' in d) = 0 then
    x := array[$q$return poi.altas_ext(poi.cert_ext(poi.datos_ext(r, cc, per), s, cc, per), s, cc, per);$q$, $q$return poi.altas_ext(poi.cert_ext(poi.datos_ext(r, cc, per), s, cc, per), s, cc, per) || jsonb_build_object('leido', now());$q$];
    if position(x[1] in d) = 0 then raise exception 'poi_api'; end if; execute replace(d, x[1], x[2]);
  end if;
  -- e) PEI
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'pei_json';
  if position('regexp_replace' in d) = 0 then
    foreach x slice 1 in array array[[$q$select a.cod_aei, count($q$, $q$select 'AEI.' || regexp_replace(a.cod_aei, '^AEI[. ]*', '') cod_aei, count($q$], [$q$group by a.cod_aei$q$, $q$group by 1$q$]] loop
      if position(x[1] in d) = 0 then raise exception 'pei_json: %', x[1]; end if; d := replace(d, x[1], x[2]);
    end loop;
    execute d;
  end if;
  -- f) nombres del historial
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'hist_campo';
  if position('pa_m' in d) = 0 then
    foreach x slice 1 in array array[[$q$'id', 'total_a1', 'total_a2', 'total_a3', $q$, $q$'id', 'pa_propio', $q$],
      [$q$    when k ~ '^apm_a[123]$'$q$, $q$    when k ~ '^total_a[123]$' then 'Total ' || (per + right(k, 1)::int - 1)
    when k = 'pa_m'               then 'Meta de la actividad ' || per
    when k = 'pa_repr'            then 'Meta representativa'
    when k = 'pa_acum'            then 'Meta acumulable'
    when k = 'pa_um'              then 'Unidad de medida (PA 2)'
    when k = 'aoi_codigo'         then 'Código AOI'
    when k = 'sec_func_2027'      then 'Sec_func 2027'
    when k = 'cod_oei'            then 'Código OEI'
    when k = 'oei'                then 'OEI'
    when k = 'cod_aei'            then 'Código AEI'
    when k = 'aei'                then 'AEI'
    when k = 'num'                then 'N° de recurso'
    when k = 'concepto'           then 'Concepto'
    when k = 'excepcion'          then 'Excepción de la Ley'
    when k ~ '^apm_a[123]$'$q$]] loop
      if position(x[1] in d) = 0 then raise exception 'hist_campo: %', x[1]; end if; d := replace(d, x[1], x[2]);
    end loop;
    execute d;
  end if;
  -- g) búsqueda del historial
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'hist_filtro';
  if position('q.lote' in d) = 0 then
    x := array[$q$or lower(concat_ws(' ', h.usuario, h.id_ao, h.centro_costo, h.registro, h.descripcion, h.campo, h.antes, h.despues, h.seccion))
                                         like '%' || lower(poi.t(p ->> 'q', 100)) || '%')$q$, $q$or h.lote in (select q.lote from poi.historial q -- todo lo que se guardó junto
          where lower(concat_ws(' ', q.usuario, q.id_ao, q.centro_costo, q.registro, q.descripcion, q.campo, q.antes, q.despues, q.seccion)) like '%' || lower(poi.t(p ->> 'q', 100)) || '%'))$q$];
    if position(x[1] in d) = 0 then raise exception 'hist_filtro'; end if; execute replace(d, x[1], x[2]);
  end if;
end $m$;
