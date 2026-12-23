-- 43_filtro_ley_2027.sql · Programación mensual: el filtro Libre/Restringida usa la Ley del año (poi.restringida). Re-ejecutable. Requiere 42.
do $do$ declare d text := pg_get_functiondef('poi.prog_detalle'::regproc); o text; begin
  if position('poi.restringida' in d) = 0 then
    o := d; d := replace(d, $q$(select coalesce(jsonb_agg(clasificador), '[]') from poi.clasif_restringido)$q$, $q$(select coalesce(jsonb_agg(c), '[]') from (select clasificador c from poi.partida where periodo = per union select clasificador from poi.pm3_recurso where periodo = per) z where poi.restringida(c, per))$q$);
    if d = o then raise exception 'prog_detalle cambió'; end if; execute d;
  end if;
end $do$;
