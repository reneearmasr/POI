-- 34_ids_sin_recorte.sql · Correlativos de ids sin recorte (Renee, 18/12/2026)
-- lpad('100', 2, '0') devuelve '10': con más de 99 recursos (UA, AO27-053: 112) el recurso 100 tomaba el id del 10
-- y el guardado fallaba con «ON CONFLICT DO UPDATE command cannot affect row a second time».
-- Se cambia lpad(x, n, '0') por lpad(x, greatest(n, length(x)), '0') en los correlativos. Re-ejecutable.
do $do$
declare
  f text; d text; d2 text;
  pats text[] := array['max_t::text, 2', 'max_r::text, 2', '(v_max + 1)::text, 2', 'v_max::text, 3', 'n::text, 3', 'k::text, 3'];
  p text; x text; n text;
begin
  foreach f in array array['poi.guardar_ao(jsonb,text,jsonb)', 'poi.resolver_nmp(jsonb,jsonb)', 'poi.cargar_apm(jsonb,integer,jsonb)', 'poi.crear_meta(jsonb,text,jsonb)'] loop
    d := pg_get_functiondef(f::regprocedure); d2 := d;
    foreach p in array pats loop
      x := split_part(p, ', ', 1); n := split_part(p, ', ', 2);
      d2 := replace(d2, 'lpad(' || p || ', ''0'')', 'lpad(' || x || ', greatest(' || n || ', length(' || x || ')), ''0'')');
    end loop;
    if d2 <> d then execute d2; end if;
  end loop;
end $do$;
