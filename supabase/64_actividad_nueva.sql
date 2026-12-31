-- 64_actividad_nueva.sql · Botón «+ Actividad nueva» en Programación (Renee, 30/12/2026). Re-ejecutable.
-- crear_actividad: crea la AOI y su primera meta, sin crédito. codigo_aoi: reemplaza el código provisional AOI-N001 por el de CEPLAN.
begin;
create or replace function poi.crear_actividad(s jsonb, cc text, b jsonb) returns jsonb
language plpgsql as $$
declare
  v_nom text := poi.t(b ->> 'nombre', 500);
  v_um  text := poi.t(b ->> 'unidad_medida', 100);
  v_cod text := upper(poi.t(b ->> 'codigo', 30));
  v_aei text := poi.t(b ->> 'aei', 20);
  v_base text := poi.t(b ->> 'base', 20);
  per int := poi.per_activo();
  ae poi.pei_elemento; oe poi.pei_elemento; un poi.ao; ba poi.ao;
  est text; otro text; n int; k int; v_id text; v_sf text;
begin
  if coalesce(cc, '') = '' then perform poi.falla('Selecciona un centro de costo.'); end if;
  if (select estado from poi.periodo where anio_ini = per) is distinct from 'ACTIVO' then perform poi.falla('El periodo está cerrado: solo se puede consultar.'); end if;
  if s ->> 'r' is distinct from 'OPP' then
    est := poi.registro_estado(per, cc);
    if est not in ('EN REGISTRO', 'OBSERVADO') then
      perform poi.falla('Tu registro está ' || lower(est) || ': no se puede modificar. Si necesitas corregir algo, pide a OPP que lo habilite.');
    end if;
  end if;
  if v_nom = '' then perform poi.falla('Escribe el nombre de la actividad operativa.'); end if;
  if v_um = '' then perform poi.falla('Escribe la unidad de medida.'); end if;
  select * into ae from poi.pei_elemento where codigo = v_aei and tipo = 'AEI';
  if not found then perform poi.falla('Elige la acción estratégica institucional (AEI) a la que contribuye.'); end if;
  select * into oe from poi.pei_elemento where codigo = ae.oei and tipo = 'OEI';
  -- Órgano, unidad y ubigeo salen de una actividad de la misma unidad; la cadena funcional, solo de la que se eligió
  select * into un from poi.ao where periodo = per and centro_costo = cc order by orden, id_ao limit 1;
  if not found then perform poi.falla('No hay actividades cargadas para ' || cc || ' en este periodo. Pide a OPP que revise el centro de costo.'); end if;
  if v_base <> '' then
    select * into ba from poi.ao where id_ao = v_base and periodo = per and centro_costo = cc;
    if not found then perform poi.falla('La cadena funcional elegida no pertenece a ' || cc || '.'); end if;
  end if;

  perform pg_advisory_xact_lock(hashtext('poi.crear_meta'));
  if exists (select 1 from poi.aoi where periodo = per and centro_costo = cc and poi.nnorm(nombre) = poi.nnorm(v_nom)) then
    perform poi.falla('Ya hay una actividad operativa con ese nombre en ' || cc || '. Si es otra meta de la misma actividad, usa «+ Meta nueva».');
  end if;
  if v_cod = '' then
    select coalesce(max(substring(codigo from '^AOI-N(\d+)$')::int), 0) + 1 into k from poi.aoi where periodo = per;
    v_cod := 'AOI-N' || lpad(k::text, greatest(3, length(k::text)), '0');
  else
    if v_cod !~ '^AOI\d{6,}$' then perform poi.falla('El código de la AOI debe tener la forma AOI00171700016. Si todavía no lo tienes, déjalo en blanco.'); end if;
    select centro_costo into otro from poi.aoi where periodo = per and codigo = v_cod;
    if found then perform poi.falla('La AOI ' || v_cod || ' ya está registrada en ' || otro || '.'); end if;
  end if;
  select coalesce(max(substring(id_ao from '(\d+)$')::int), 0) + 1 into n from poi.ao where periodo = per;
  v_id := 'AO' || right(per::text, 2) || '-' || lpad(n::text, greatest(3, length(n::text)), '0');
  select coalesce(max(substring(sec_func_2027 from '^N(\d+)$')::int), 0) + 1 into k from poi.ao where periodo = per;
  v_sf := 'N' || lpad(k::text, greatest(3, length(k::text)), '0');

  insert into poi.aoi (periodo, codigo, centro_costo, nombre, unidad_medida, departamento, provincia, distrito, cod_oei, oei, cod_aei, aei, actualizado, actualizado_por)
  values (per, v_cod, cc, v_nom, v_um, un.departamento, un.provincia, un.distrito, ae.oei, oe.descripcion, ae.codigo, ae.descripcion, now(), s ->> 'u');
  insert into poi.ao (id_ao, orden, cu_efp, sec_func_2027, organo, centro_costo, unidad_organica, cod_oei, oei, cod_aei, aei,
                      tipo, cod_producto, producto, programa, actividad_efp, funcion, div_fun, grp_fun,
                      nombre_ao, unidad_medida, departamento, provincia, distrito, periodo, aoi_codigo,
                      pa_repr, pa_acum, pa_um, pa_propio, actualizado, actualizado_por)
  values (v_id, coalesce((select max(orden) from poi.ao where periodo = per), 0) + 1, 'NUEVA-' || v_id, v_sf, un.organo, cc, un.unidad_organica,
          ae.oei, oe.descripcion, ae.codigo, ae.descripcion, ba.tipo, ba.cod_producto, ba.producto, ba.programa, ba.actividad_efp,
          ba.funcion, ba.div_fun, ba.grp_fun, v_nom, v_um, un.departamento, un.provincia, un.distrito, per, v_cod,
          true, true, v_um, false, now(), s ->> 'u');

  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'crearActividad', v_cod || ' · ' || cc || ' · ' || v_id || ' · ' || v_sf || ' · ' || v_nom);
  perform poi.hist_evento(s ->> 'u', 'crearActividad', cc, per, 'Creó la actividad operativa ' || v_cod || ' «' || v_nom || '» con la meta ' || v_sf || ' (sin techo)');
  return jsonb_build_object('ok', true, 'codigo', v_cod, 'id_ao', v_id, 'sec_func', v_sf);
end $$;

-- Cambia el código provisional (AOI-N001) por el que asigna CEPLAN. Los códigos definitivos no se cambian aquí.
create or replace function poi.codigo_aoi(s jsonb, cc text, b jsonb) returns jsonb
language plpgsql as $$
declare
  v_ant text := upper(poi.t(b ->> 'codigo', 30));
  v_cod text := upper(poi.t(b ->> 'nuevo', 30));
  per int := poi.per_activo(); est text; otro text;
begin
  if coalesce(cc, '') = '' then perform poi.falla('Selecciona un centro de costo.'); end if;
  if (select estado from poi.periodo where anio_ini = per) is distinct from 'ACTIVO' then perform poi.falla('El periodo está cerrado: solo se puede consultar.'); end if;
  if s ->> 'r' is distinct from 'OPP' then
    est := poi.registro_estado(per, cc);
    if est not in ('EN REGISTRO', 'OBSERVADO') then perform poi.falla('Tu registro está ' || lower(est) || ': no se puede modificar.'); end if;
  end if;
  if v_ant !~ '^AOI-N\d{3,}$' then perform poi.falla('Solo se cambia el código provisional de una actividad nueva.'); end if;
  if v_cod !~ '^AOI\d{6,}$' then perform poi.falla('El código de la AOI debe tener la forma AOI00171700016.'); end if;
  perform pg_advisory_xact_lock(hashtext('poi.crear_meta'));
  perform 1 from poi.aoi where periodo = per and codigo = v_ant and centro_costo = cc for update;
  if not found then perform poi.falla('La actividad ' || v_ant || ' no pertenece a ' || cc || '.'); end if;
  select centro_costo into otro from poi.aoi where periodo = per and codigo = v_cod;
  if found then perform poi.falla('La AOI ' || v_cod || ' ya está registrada en ' || otro || '.'); end if;
  update poi.aoi set codigo = v_cod, actualizado = now(), actualizado_por = s ->> 'u' where periodo = per and codigo = v_ant and centro_costo = cc;
  update poi.ao set aoi_codigo = v_cod, actualizado = now(), actualizado_por = s ->> 'u' where periodo = per and aoi_codigo = v_ant and centro_costo = cc;
  insert into poi.bitacora (usuario, accion, detalle) values (s ->> 'u', 'codigoAOI', v_ant || ' → ' || v_cod || ' · ' || cc);
  perform poi.hist_evento(s ->> 'u', 'codigoAOI', cc, per, 'Asignó el código ' || v_cod || ' a la actividad operativa ' || v_ant);
  return jsonb_build_object('ok', true, 'codigo', v_cod);
end $$;
revoke all on function poi.crear_actividad(jsonb, text, jsonb), poi.codigo_aoi(jsonb, text, jsonb) from public, anon, authenticated;

-- guardar_aoi acepta la ficha de una actividad con código provisional; la API y los permisos reciben las dos acciones
do $do$
declare d text;
begin
  d := pg_get_functiondef('poi.guardar_aoi(jsonb,text,jsonb)'::regprocedure);
  if position('AOI-N' in d) = 0 then
    d := replace(d, $x$if v_cod !~ '^AOI\d{6,}$' then$x$, $x$if v_cod !~ '^AOI\d{6,}$' and not (v_cod ~ '^AOI-N\d{3,}$' and exists (select 1 from poi.aoi x where x.periodo = per and x.codigo = v_cod)) then$x$);
    if position('AOI-N' in d) = 0 then raise exception 'No se pudo ajustar guardar_aoi'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure);
  if position('crearActividad' in d) = 0 then
    d := replace(d, $x$    when 'crearMeta'        then return poi.crear_meta(s, cc, p);$x$, $x$    when 'crearMeta'        then return poi.crear_meta(s, cc, p);
    when 'crearActividad'   then return poi.crear_actividad(s, cc, p);
    when 'codigoAOI'        then return poi.codigo_aoi(s, cc, p);$x$);
    if position('crearActividad' in d) = 0 then raise exception 'No se pudo agregar crearActividad a la API'; end if;
    execute d;
  end if;
end $do$;
commit;
