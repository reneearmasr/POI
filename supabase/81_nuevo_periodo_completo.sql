-- 81 · «Iniciar periodo» copia todo y queda bloqueado hasta que se autorice
-- Antes no copiaba las fichas PA 1 (poi.aoi), el código AOI de cada meta, su marca representativa/acumulable/unidad,
-- el concepto ni el número del recurso, ni los sec_func por confirmar; y cualquier administrador podía cerrar el periodo vigente.
-- Requiere 79. Se puede ejecutar más de una vez. No cambia datos.
--
-- Para autorizarlo (sirve una sola vez; al abrir el periodo se borra):
--   insert into poi.config (clave, valor) values ('abrir_periodo', '2028') on conflict (clave) do update set valor = excluded.valor;
-- Para volver a bloquearlo:
--   delete from poi.config where clave = 'abrir_periodo';
begin;
set local lock_timeout = '4s';

create or replace function poi.nuevo_periodo(s jsonb, b jsonb) returns jsonb language plpgsql set search_path to 'poi', 'extensions', 'public' as $f$
declare
  old int := poi.per_activo(); nue int := poi.per_activo() + 1;
  pre_o text := 'AO' || right(poi.per_activo()::text, 2) || '-';
  pre_n text := 'AO' || right((poi.per_activo() + 1)::text, 2) || '-';
  n_ao int; n_t int; n_r int; n_f int;
begin
  if s ->> 'r' is distinct from 'OPP' then perform poi.falla('Solo OPP puede iniciar un periodo.'); end if;
  if coalesce(b ->> 'anio_ini', '') <> nue::text then perform poi.falla('El siguiente periodo debe ser ' || nue || '–' || (nue + 2) || '. Recarga la página.'); end if;
  if coalesce(poi.cfg('abrir_periodo'), '') <> nue::text then
    perform poi.falla('Abrir el periodo ' || nue || '–' || (nue + 2) || ' está bloqueado: cierra el ' || old || '–' || (old + 2) || ' y necesita una autorización previa.');
  end if;
  if nue > coalesce(nullif(poi.cfg('anio_actual'), '')::int, extract(year from now() at time zone 'America/Lima')::int) + 1 then
    perform poi.falla('El periodo ' || nue || '–' || (nue + 2) || ' se abre a partir de ' || (nue - 1) || '.');
  end if;
  if exists (select 1 from poi.periodo where anio_ini = nue) then perform poi.falla('El periodo ' || nue || '–' || (nue + 2) || ' ya existe.'); end if;

  insert into poi.periodo (anio_ini, nombre, estado, creado_por) values (nue, 'POI Multianual ' || nue || '–' || (nue + 2), 'ACTIVO', s ->> 'u');
  update poi.periodo set estado = 'CERRADO' where anio_ini = old;

  -- Fichas PA 1
  insert into poi.aoi (periodo, codigo, centro_costo, nombre, descripcion, beneficiarios, unidad_medida, indicador, medio_verificacion,
                       departamento, provincia, distrito, cod_oei, oei, cod_aei, aei, cod_inversion, desc_inversion, cod_componente, desc_componente,
                       actualizado, actualizado_por)
  select nue, codigo, centro_costo, nombre, descripcion, beneficiarios, unidad_medida, indicador, medio_verificacion,
         departamento, provincia, distrito, cod_oei, oei, cod_aei, aei, cod_inversion, desc_inversion, cod_componente, desc_componente,
         null, null
    from poi.aoi where periodo = old;
  get diagnostics n_f = row_count;

  -- La fila mensual de la meta (pa_m, pa_propio) es solo del primer año y no se copia:
  -- en el periodo nuevo la meta sale de sus tareas representativas, hasta que la unidad registre la suya
  insert into poi.ao (id_ao, orden, cu_efp, sec_func_2026, sec_func_2027, organo, centro_costo, unidad_organica, cod_oei, oei, cod_aei, aei,
                      tipo, cod_producto, producto, programa, actividad_efp, funcion, div_fun, grp_fun, finalidad, nombre_ao, descripcion,
                      beneficiarios, indicador, medio_verificacion, departamento, provincia, distrito, unidad_medida,
                      meta_a1, meta_a2, meta_a3, actualizado, actualizado_por, periodo, prioridad, aoi_codigo, pa_repr, pa_acum, pa_um)
  select pre_n || substr(id_ao, length(pre_o) + 1), orden, cu_efp, sec_func_2026, sec_func_2027, organo, centro_costo, unidad_organica, cod_oei, oei, cod_aei, aei,
         tipo, cod_producto, producto, programa, actividad_efp, funcion, div_fun, grp_fun, finalidad, nombre_ao, descripcion,
         beneficiarios, indicador, medio_verificacion, departamento, provincia, distrito, unidad_medida,
         meta_a2, meta_a3, 0, null, null, nue, prioridad, aoi_codigo, pa_repr, pa_acum, pa_um
    from poi.ao where periodo = old;
  get diagnostics n_ao = row_count;

  insert into poi.sec_func_pend (id_ao)
  select pre_n || substr(q.id_ao, length(pre_o) + 1) from poi.sec_func_pend q join poi.ao a on a.id_ao = q.id_ao where a.periodo = old;

  insert into poi.partida (llave, orden, id_ao, cu_efp, centro_costo, ff, rubro, clasificador, clasificador_desc, concepto1, concepto2, reserva,
                           apm_a1, apm_a2, apm_a3, meses, periodo)
  select nue || substr(llave, 5), orden, pre_n || substr(id_ao, length(pre_o) + 1), cu_efp, centro_costo, ff, rubro, clasificador, clasificador_desc,
         concepto1, concepto2, reserva, apm_a2, apm_a3, 0, poi.ceros(), nue
    from poi.partida where periodo = old;

  insert into poi.pm2_tarea (id_tarea, id_ao, centro_costo, codigo, nombre, repr, acum, um, m_a1, m_a2, m_a3, total_a1, total_a2, total_a3,
                             estado, origen, actualizado, actualizado_por, propio, periodo)
  select pre_n || substr(id_tarea, length(pre_o) + 1), pre_n || substr(id_ao, length(pre_o) + 1), centro_costo, codigo, nombre, repr, acum, um,
         m_a2, m_a3, poi.ceros(), total_a2, total_a3, 0, estado, 'Periodo ' || old, null, null, propio, nue
    from poi.pm2_tarea where periodo = old and estado <> 'ELIMINADA';
  get diagnostics n_t = row_count;

  insert into poi.pm3_recurso (id_rec, id_ao, centro_costo, codigo_tarea, recurso, um, ff, rubro, clasificador, llave, n_prevision,
                               cant_a1, cant_a2, cant_a3, m_a1, m_a2, m_a3, total_a1, total_a2, total_a3,
                               estado, origen, actualizado, actualizado_por, periodo, item_codigo, concepto, num)
  select pre_n || substr(id_rec, length(pre_o) + 1), pre_n || substr(id_ao, length(pre_o) + 1), centro_costo, codigo_tarea, recurso, um, ff, rubro,
         clasificador, case when coalesce(llave, '') = '' then llave else nue || substr(llave, 5) end, n_prevision,
         cant_a2, cant_a3, '', m_a2, m_a3, poi.ceros(), total_a2, total_a3, 0, estado, 'Periodo ' || old, null, null, nue, item_codigo, concepto, num
    from poi.pm3_recurso where periodo = old and estado <> 'ELIMINADA';
  get diagnostics n_r = row_count;

  delete from poi.config where clave = 'abrir_periodo'; -- la autorización sirve una sola vez
  insert into poi.bitacora (usuario, accion, detalle)
  values (s ->> 'u', 'nuevoPeriodo', nue || '–' || (nue + 2) || ' · ' || n_f || ' fichas PA 1, ' || n_ao || ' AO, ' || n_t || ' tareas, ' || n_r || ' recursos');
  return jsonb_build_object('ok', true, 'periodo', nue, 'nombre', 'POI Multianual ' || nue || '–' || (nue + 2), 'fichas', n_f, 'aos', n_ao, 'tareas', n_t, 'recursos', n_r);
end $f$;

do $x$
declare d text; a text;
begin
  -- La página sabe si está autorizado y recién ahí muestra el botón
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); a := '''cod_aoi'', poi.cod_aoi(per), ';
  if position('abrir_periodo' in d) = 0 then
    if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'poi_api: no coincide la línea de datos'; end if;
    execute replace(d, a, a || '''abrir_periodo'', case when s ->> ''r'' = ''OPP'' then poi.cfg(''abrir_periodo'') end, ');
  end if;
end $x$;
commit;
