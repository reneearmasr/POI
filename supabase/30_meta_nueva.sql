-- 30_meta_nueva.sql · Meta (sec_func) nueva sin techo dentro de una AOI (Renee, 16/12/2026)
-- El área crea una meta con sec_func temporal (N001, N002…) bajo una de sus AOI. No tiene partidas de la Ley,
-- así que sus recursos se guardan como no priorizados (DEMANDA ADICIONAL) con FF y clasificador escritos a mano,
-- hasta que una NMP o la habilitación del sec_func en el SIAF le dé techo. Re-ejecutable.

create or replace function poi.crear_meta(s jsonb, cc text, b jsonb) returns jsonb
language plpgsql as $$
declare
  v_aoi text := poi.t(b ->> 'aoi');
  v_nom text := poi.t(b ->> 'nombre', 500);
  v_um  text := poi.t(b ->> 'unidad_medida', 100);
  per int := poi.per_activo();
  base poi.ao; n int; k int; v_id text; v_sf text; est text;
begin
  if coalesce(cc, '') = '' then perform poi.falla('Selecciona un centro de costo.'); end if;
  if v_nom = '' then perform poi.falla('Escribe el nombre de la meta.'); end if;
  if v_um = '' then perform poi.falla('Escribe la unidad de medida de la meta.'); end if;
  if (select estado from poi.periodo where anio_ini = per) <> 'ACTIVO' then perform poi.falla('El periodo está cerrado: solo se puede consultar.'); end if;
  if s ->> 'r' <> 'OPP' then
    est := poi.registro_estado(per, cc);
    if est not in ('EN REGISTRO', 'OBSERVADO') then
      perform poi.falla('Tu registro está ' || lower(est) || ': no se puede modificar. Si necesitas corregir algo, pide a OPP que lo habilite.');
    end if;
  end if;
  select * into base from poi.ao where centro_costo = cc and periodo = per and aoi_codigo = v_aoi order by orden, id_ao limit 1;
  if not found then perform poi.falla('La AOI ' || v_aoi || ' no tiene metas en el centro de costo ' || cc || '.'); end if;

  perform pg_advisory_xact_lock(hashtext('poi.crear_meta'));
  select coalesce(max(substring(id_ao from '(\d+)$')::int), 0) + 1 into n from poi.ao where periodo = per;
  v_id := 'AO' || right(per::text, 2) || '-' || lpad(n::text, 3, '0');
  select coalesce(max(substring(sec_func_2027 from '^N(\d+)$')::int), 0) + 1 into k from poi.ao where periodo = per;
  v_sf := 'N' || lpad(k::text, 3, '0');

  insert into poi.ao (id_ao, orden, cu_efp, sec_func_2027, organo, centro_costo, unidad_organica, cod_oei, oei, cod_aei, aei,
                      tipo, cod_producto, producto, programa, actividad_efp, funcion, div_fun, grp_fun,
                      nombre_ao, unidad_medida, departamento, provincia, distrito, periodo, aoi_codigo,
                      pa_repr, pa_acum, pa_um, pa_propio, actualizado, actualizado_por)
  values (v_id, coalesce((select max(orden) from poi.ao where periodo = per), 0) + 1, 'NUEVA-' || v_id, v_sf, base.organo, cc, base.unidad_organica,
          base.cod_oei, base.oei, base.cod_aei, base.aei, base.tipo, base.cod_producto, base.producto, base.programa, base.actividad_efp,
          base.funcion, base.div_fun, base.grp_fun, v_nom, v_um, base.departamento, base.provincia, base.distrito, per, v_aoi,
          false, true, v_um, false, now(), s ->> 'u');

  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'crearMeta', v_id || ' · ' || v_sf || ' · AOI ' || v_aoi || ' · ' || v_nom);
  perform poi.hist_evento(s ->> 'u', 'crearMeta', cc, per, 'Creó la meta nueva ' || v_sf || ' «' || v_nom || '» (sin techo) en la AOI ' || v_aoi);
  return jsonb_build_object('ok', true, 'id_ao', v_id, 'sec_func', v_sf);
end $$;

-- poi_api: acción crearMeta
do $do$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
begin
  if position('crearMeta' in d) = 0 then
    d := replace(d, $x$when 'guardarAOI'       then return poi.guardar_aoi(s, cc, p);$x$,
                    $x$when 'guardarAOI'       then return poi.guardar_aoi(s, cc, p);
    when 'crearMeta'        then return poi.crear_meta(s, cc, p);$x$);
    if position('crearMeta' in d) = 0 then raise exception 'No se pudo agregar crearMeta a poi_api'; end if;
    execute d;
  end if;
end $do$;

-- guardar_ao: una meta sin partidas (meta nueva) puede tener solo recursos no priorizados
do $do$
declare d text := pg_get_functiondef('poi.guardar_ao(jsonb,text,jsonb)'::regprocedure);
begin
  if position('meta sin partidas' in d) = 0 then
    d := replace(d, $x$if not exists (select 1 from _r where not dem and not elim) then perform poi.falla('La actividad debe tener al menos un recurso (PM3).'); end if;$x$,
                    $x$-- meta sin partidas: basta un recurso no priorizado
  if not exists (select 1 from _r where not elim and (not dem or not exists (select 1 from poi.partida where id_ao = v_id))) then perform poi.falla('La actividad debe tener al menos un recurso (PM3).'); end if;$x$);
    if position('meta sin partidas' in d) = 0 then raise exception 'No se pudo ajustar guardar_ao'; end if;
    execute d;
  end if;
end $do$;
