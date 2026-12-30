-- 62_pei_actividades.sql · Cada AEI de la matriz del PEI lleva la lista de sus actividades operativas con indicador, unidad, metas y programado
-- (pedido de Renee, 29/12/2026). Re-ejecutable. Va después de 61. Solo lectura: no cambia ningún dato.
create or replace function poi.pei_actividades(per integer, cod text) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id_ao, 'aoi', coalesce(a.aoi_codigo, ''),
           'sf', coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')),
           'cc', a.centro_costo, 'nombre', coalesce(nullif(a.nombre_ao, ''), a.finalidad, ''),
           'ind', coalesce(a.indicador, ''), 'um', coalesce(a.unidad_medida, ''),
           'metas', jsonb_build_array(coalesce(a.meta_a1, 0), coalesce(a.meta_a2, 0), coalesce(a.meta_a3, 0)),
           'prio', r.prio) order by r.prio desc, a.id_ao), '[]')
    from poi.ao a
    cross join lateral (select coalesce(sum(q.total_a1), 0) prio from poi.pm3_recurso q where q.id_ao = a.id_ao and q.estado = 'ACTIVA') r
   where a.periodo = per and 'AEI.' || regexp_replace(a.cod_aei, '^AEI[. ]*', '') = pei_actividades.cod
$$;
do $$
declare d text := pg_get_functiondef('poi.pei_json(integer)'::regprocedure); v text := $q$'indicadores', coalesce((select$q$;
begin
  if strpos(d, 'pei_actividades') > 0 then return; end if;
  if length(d) - length(replace(d, v, '')) <> length(v) then raise exception 'pei_json: no se encontró el punto de inserción'; end if;
  execute replace(d, v, $q$'acts', case when e.tipo = 'AEI' then poi.pei_actividades(per, e.codigo) else '[]'::jsonb end,
           $q$ || v);
end $$;
revoke all on function poi.pei_actividades(integer, text) from public, anon, authenticated;
