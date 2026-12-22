-- 37_prog_detalle.sql · Detalle de la programación para los filtros y los dos Excel del panel OPP (22/12/2026). Re-ejecutable.
-- Los nombres de los sectoristas se cargan solo en la base (poi.sectorista); aquí no se publican.
create table if not exists poi.sectorista (
  centro_costo text not null, tipo text not null default '', nombre text not null, primary key (centro_costo, tipo));   -- tipo '' = todas; 'Inversiones' = solo sus inversiones
create table if not exists poi.clasif_restringido (clasificador text primary key);  -- los demás son «Libre» (criterio del Tablero de ejecución)
alter table poi.sectorista enable row level security;
alter table poi.clasif_restringido enable row level security;
insert into poi.clasif_restringido(clasificador) select unnest(string_to_array(
 '2.1.1.1.1.3,2.1.1.1.1.4,2.1.1.1.2.1,2.1.1.10.1.1,2.1.1.13.1.1,2.1.1.13.1.2,2.1.1.9.1.1,2.1.1.9.1.2,2.1.1.9.1.3,2.1.1.9.1.4,2.1.1.9.3.13,2.1.1.9.3.14,2.1.1.9.3.99,2.1.3.1.1.1,2.1.3.1.1.13,2.1.3.1.1.15,2.1.3.1.1.6,2.3.1.11.1.1,2.3.1.11.1.2,2.3.1.11.1.3,2.3.1.11.1.4,2.3.1.11.1.5,2.3.1.11.1.6,2.3.1.6.1.1,2.3.1.6.1.2,2.3.1.6.1.3,2.3.1.6.1.4,2.3.1.6.1.99,2.3.2.2.1.1,2.3.2.2.1.2,2.3.2.2.2.1,2.3.2.2.2.2,2.3.2.2.2.3,2.3.2.2.4.1,2.3.2.4.2.1,2.3.2.4.5.1,2.3.2.4.6.1,2.3.2.4.7.1,2.3.2.4.99.99,2.3.2.7.1.1,2.3.2.7.1.99,2.3.2.7.11.99', ','))
on conflict do nothing;

create or replace function poi.prog_detalle(s jsonb, per integer) returns jsonb language plpgsql stable as $f$
begin
  if s ->> 'r' <> 'OPP' then perform poi.falla('Solo OPP puede ver el detalle de todas las unidades orgánicas.'); end if;
  per := coalesce(per, poi.per_activo());
  return jsonb_build_object('ok', true,
    'aos', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id_ao,
        'sf', coalesce(nullif(a.sec_func_2027, ''), lpad(a.sec_func_2026, 4, '0')), 'og', a.organo, 'cc', a.centro_costo, 'uo', a.unidad_organica,
        'oei', coalesce(nullif(x.cod_oei, ''), a.cod_oei), 'aei', coalesce(nullif(x.cod_aei, ''), a.cod_aei),
        'aoi', a.aoi_codigo, 'aon', coalesce(x.nombre, a.nombre_ao), 'ti', a.tipo, 'pr', a.programa,
        'se', coalesce((select t.nombre from poi.sectorista t where t.centro_costo = a.centro_costo and t.tipo in (a.tipo, '') order by t.tipo desc limit 1), ''))
        order by a.orden, a.id_ao), '[]')
      from poi.ao a left join poi.aoi x on x.codigo = a.aoi_codigo and x.periodo = a.periodo where a.periodo = per),
    'tar', (select coalesce(jsonb_agg(jsonb_build_array(t.id_ao, t.codigo, t.nombre)), '[]') from poi.pm2_tarea t where t.periodo = per and t.estado = 'ACTIVA'),
    -- partidas con techo: id_ao, rubro, clasificador, descripción, concepto, detalle, techo del año 1
    'par', (select coalesce(jsonb_agg(jsonb_build_array(p.id_ao, p.rubro, p.clasificador, p.clasificador_desc, p.concepto2, p.concepto1, p.apm_a1)), '[]') from poi.partida p where p.periodo = per),
    -- recursos activos: id_ao, tarea, n.º, recurso, rubro, clasificador, cantidad, meses, total
    'rec', (select coalesce(jsonb_agg(jsonb_build_array(r.id_ao, r.codigo_tarea, r.num, r.recurso, coalesce(p.rubro::text, nullif(r.rubro, ''), ''), r.clasificador, r.cant_a1, r.m_a1, r.total_a1)), '[]')
      from poi.pm3_recurso r left join poi.partida p on p.llave = r.llave where r.periodo = per and r.estado = 'ACTIVA'),
    'res', (select coalesce(jsonb_agg(clasificador), '[]') from poi.clasif_restringido));
end $f$;

do $do$
declare d text := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); d2 text;
begin
  if d not like '%progDetalle%' then
    d2 := replace(d, 'when ''usuarios''         then return poi.usuarios(s);', 'when ''usuarios''         then return poi.usuarios(s);' || E'\n    when ''progDetalle''      then return poi.prog_detalle(s, per);');
    if d2 = d then raise exception 'poi_api cambió: revisar el parche'; end if;
    execute d2;
  end if;
end $do$;
