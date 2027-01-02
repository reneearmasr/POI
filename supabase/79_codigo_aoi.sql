-- 79 · Código AOI a la vista en lugar del código interno (AO27-017)
-- El código interno sigue siendo la llave entre actividades, tareas, recursos y notas: aquí no cambia ningún dato.
-- Requiere 78. Se puede ejecutar más de una vez.
begin;
set local lock_timeout = '4s';

-- Equivalencia del periodo: {"AO27-017": ["AOI00171700072", "0001"]}. Las actividades sin AOI llevan el código vacío
create or replace function poi.cod_aoi(per int) returns jsonb language sql stable set search_path to 'pg_catalog' as $f$
  select coalesce(jsonb_object_agg(a.id_ao, jsonb_build_array(coalesce(a.aoi_codigo, ''), coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')))), '{}')
    from poi.ao a where a.periodo = coalesce(per, poi.per_activo())
$f$;

do $p$
declare r text;
begin
  revoke all on function poi.cod_aoi(int) from public;
  for r in select rolname from pg_roles where rolname in ('anon', 'authenticated') loop execute format('revoke all on function poi.cod_aoi(int) from %I', r); end loop;
end $p$;

do $x$
declare d text; a text; b text;
begin
  -- La página recibe la equivalencia al cargar los datos
  d := pg_get_functiondef('public.poi_api(jsonb)'::regprocedure); a := '''sm'', true, ''sm2'', true,'; b := '''cod_aoi'', poi.cod_aoi(per), ' || a;
  if position('poi.cod_aoi(' in d) = 0 then
    if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'poi_api: no coincide la línea de datos'; end if;
    execute replace(d, a, b);
  end if;
  -- El buscador del Historial también encuentra por código AOI
  d := pg_get_functiondef('poi.hist_filtro(jsonb, text, integer, jsonb)'::regprocedure);
  a := 'like ''%'' || lower(poi.t(p ->> ''q'', 100)) || ''%''))';
  b := 'like ''%'' || lower(poi.t(p ->> ''q'', 100)) || ''%''' || chr(10) || '             or q.id_ao in (select z.id_ao from poi.ao z where lower(z.aoi_codigo) like ''%'' || lower(poi.t(p ->> ''q'', 100)) || ''%'')))';
  if position('z.aoi_codigo' in d) = 0 then
    if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'hist_filtro: no coincide la búsqueda'; end if;
    execute replace(d, a, b);
  end if;
end $x$;
commit;
