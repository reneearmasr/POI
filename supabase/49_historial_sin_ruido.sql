-- 49. El historial no registra cambios de vacío a vacío (23/12/2026)
-- Al guardar una actividad, un dato nulo que pasaba a texto en blanco salía como cambio. Se puede volver a ejecutar.
do $m$
declare d text; a text;
begin
  d := pg_get_functiondef('poi.tg_historial()'::regprocedure);
  if position('vacío a vacío' in d) > 0 then return; end if;
  a := d;
  d := replace(d, $q$    if jsonb_typeof(n -> k) = 'array' or jsonb_typeof(o -> k) = 'array' then$q$, $q$    continue when poi.hist_val(k, o -> k) = poi.hist_val(k, n -> k); -- de vacío a vacío (nulo y texto en blanco) no es un cambio
    if jsonb_typeof(n -> k) = 'array' or jsonb_typeof(o -> k) = 'array' then$q$);
  if d = a then raise exception 'tg_historial: no se encontró el punto'; end if;
  execute d;
end $m$;
