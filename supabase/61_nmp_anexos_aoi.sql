-- 61_nmp_anexos_aoi.sql · Los anexos de la nota llevan el código AOI y el sec_func de cada actividad (pedido de Renee, 29/12/2026). Re-ejecutable. Va después de 60.
create or replace function pg_temp.parche(fn regprocedure, marca text, v text[]) returns void language plpgsql as $f$
declare d text := pg_get_functiondef(fn); i int;
begin
  if strpos(d, marca) > 0 then return; end if;
  for i in 1..array_length(v, 1) by 2 loop
    if length(d) - length(replace(d, v[i], '')) <> length(v[i]) then raise exception '% (%)', fn, (i + 1) / 2; end if;
    d := replace(d, v[i], v[i + 1]);
  end loop;
  execute d;
end $f$;
select pg_temp.parche('poi.nmp_anexos(jsonb,jsonb)', $q$'aoi', coalesce(a.aoi_codigo$q$, array[
$q$jsonb_build_object('id_ao', a.id_ao, 'nombre', coalesce(nullif(a.nombre_ao, ''), a.finalidad, ''),$q$,
$q$jsonb_build_object('id_ao', a.id_ao, 'aoi', coalesce(a.aoi_codigo, ''), 'sec_func', coalesce(nullif(a.sec_func_2027, ''), lpad(coalesce(a.sec_func_2026, ''), 4, '0')), 'nombre', coalesce(nullif(a.nombre_ao, ''), a.finalidad, ''),$q$]);
