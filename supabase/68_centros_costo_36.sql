-- 68_centros_costo_36.sql · Contenido mínimo: «N° de centros de costo» cuenta los que tienen programación cargada; UP y UPO van dentro de la OPP
-- (pedido de Renee, 31/12/2026). Re-ejecutable. Va después de 67. Solo cambia una cifra del reporte: no toca datos.
do $$
declare d text := pg_get_functiondef('poi.contenido_minimo(jsonb,text,integer)'::regprocedure);
  v text := $q$(select count(distinct centro_costo) from a)$q$;
  n text := $q$(select count(distinct case when cca in ('UP', 'UPO') then 'OPP' else cca end) from r where estado = 'ACTIVA' and coalesce(total_a1, 0) + coalesce(total_a2, 0) + coalesce(total_a3, 0) > 0)$q$;
begin
  if strpos(d, n) > 0 then return; end if;
  if length(d) - length(replace(d, v, '')) <> length(v) then raise exception 'contenido_minimo: no se encontró el conteo de centros de costo'; end if;
  execute replace(d, v, n);
end $$;
