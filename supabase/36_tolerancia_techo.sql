-- 36_tolerancia_techo.sql · «Completa» acepta hasta S/ 1 de diferencia por partida con el techo (Renee, 22/12/2026)
-- Igual que el cuadre con el CMN. No cambia el guardado: ninguna partida puede superar su techo. Re-ejecutable.
do $do$
declare d text := pg_get_functiondef('poi.panel(integer)'::regprocedure); d2 text;
begin
  d2 := replace(d, 'bool_and(round(g1, 2) = round(apm_a1, 2))', 'bool_and(abs(round(g1, 2) - round(apm_a1, 2)) <= 1)');
  if d2 not like '%<= 1)%' then raise exception 'poi.panel cambió: revisar el parche'; end if;
  if d2 <> d then execute d2; end if;
end $do$;
