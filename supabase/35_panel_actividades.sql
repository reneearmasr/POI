-- 35_panel_actividades.sql · El panel cuenta actividades operativas (AOI) y no solo metas (Renee, 22/12/2026)
-- La tarjeta «Actividades cargadas: 67 de 71» contaba metas (sec_func), incluidas 4 sin presupuesto en la Ley.
-- poi.panel(per) agrega por centro de costo: aois, aois_carg (todas sus metas cargadas), metas_ley y metas_ley_carg.
-- Solo cuentan las metas con techo del primer año o ya cargadas. Re-ejecutable.
do $do$
declare d text := pg_get_functiondef('poi.panel(integer)'::regprocedure);
begin
  if d like '%metas_ley_carg%' then return; end if;
  d := replace(d, 'select a.id_ao, a.centro_costo, a.unidad_organica, a.actualizado,',
                  'select a.id_ao, coalesce(nullif(a.aoi_codigo, ''''), a.id_ao) aoi, a.centro_costo, a.unidad_organica, a.actualizado,');
  d := replace(d, '''completas'', x.completas,',
                  '''completas'', x.completas, ''aois'', x.aois, ''aois_carg'', x.aois - x.aois_falta, ''metas_ley'', x.metas_ley, ''metas_ley_carg'', x.metas_ley_carg,');
  d := replace(d, 'count(*) filter (where not cmn_ok) aos_dif,',
                  'count(*) filter (where not cmn_ok) aos_dif,
                 count(distinct aoi) filter (where apm1 > 0 or cargada) aois,
                 count(distinct aoi) filter (where apm1 > 0 and not cargada) aois_falta,
                 count(*) filter (where apm1 > 0 or cargada) metas_ley,
                 count(*) filter (where cargada) metas_ley_carg,');
  if d not like '%a.id_ao) aoi,%' or d not like '%x.aois_falta%' or d not like '%not cargada) aois_falta%' then
    raise exception 'poi.panel cambió: revisar el parche';
  end if;
  execute d;
end $do$;

-- «Sin prioridad» del panel: tampoco cuenta las metas sin presupuesto
do $do$
declare d text := pg_get_functiondef('poi.panel(integer)'::regprocedure); d2 text;
begin
  d2 := replace(d, 'count(*) filter (where sin_pri) sin_pri', 'count(*) filter (where sin_pri and (apm1 > 0 or cargada)) sin_pri');
  if d2 <> d then execute d2; end if;
end $do$;
