-- Seguimiento con los filtros de la Programación financiera mensual: órgano, programa, actividad operativa y partida restringida.
-- Requiere 52_seguimiento_recursos.sql. Se puede volver a ejecutar.
do $m$ declare d text; a text; begin
  select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'seguimiento';
  if position('aois' in d) = 0 then a := d;
    d := replace(d, $q$ aei
      from poi.ao o where$q$, $q$ aei,
           jsonb_agg(distinct coalesce(o.aoi_codigo, 'Sin AOI') || ' ' || coalesce(x.nombre, o.nombre_ao, '')) aois
      from poi.ao o left join poi.aoi x on x.codigo = o.aoi_codigo and x.periodo = o.periodo where$q$);
    d := replace(d, 'x.tipo tipo,', 'x.tipo tipo, x.programa pg,');
    d := replace(d, 'm.aos, coalesce', 'm.aos, m.aois, coalesce');
    d := replace(d, $q$'aos', aos,$q$, $q$'aos', aos, 'aois', aois, 'pg', left(pg, 4),$q$);
    d := replace(d, $q$    'aeis', ($q$, $q$    'orgs', (select jsonb_object_agg(u, g) from (select centro_costo u, min(organo) g from poi.ao where periodo = per and (coalesce(cc, '') = '' or centro_costo = cc) group by 1) w),
    'res', (select coalesce(jsonb_agg(c), '[]') from (select distinct x ->> 'cl' c from jsonb_array_elements(coalesce(r, '[]'::jsonb)) x) w where poi.restringida(c, per)),
    'aeis', ($q$);
    if (select count(*) from unnest(array['jsonb_agg(distinct', 'x.programa pg', 'm.aois', '''aois''', '''orgs''', '''res''']) t where position(t in d) = 0) > 0 then raise exception 'seguimiento'; end if;
    execute d; end if;
end $m$;
