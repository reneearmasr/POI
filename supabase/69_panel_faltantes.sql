-- 69_panel_faltantes.sql · Panel: cuántos SEC.FUN cargados tienen pendiente la ficha, la meta física, el cuadre con el techo o el cuadre CMN
-- (pedido de Renee, 31/12/2026, para la tarjeta «SEC.FUN por completar» del Inicio). Re-ejecutable. Va después de 68. No toca datos.
do $$
declare d text := pg_get_functiondef('poi.panel(integer)'::regprocedure);
  a1 text := $q$'metas_ley_carg', x.metas_ley_carg,$q$;
  b1 text := $q$'metas_ley_carg', x.metas_ley_carg, 'falta_ficha', x.falta_ficha, 'falta_fisica', x.falta_fisica, 'falta_cuadre', x.falta_cuadre, 'falta_cmn', x.falta_cmn,$q$;
  a2 text := $q$count(*) filter (where not cmn_ok) aos_dif,$q$;
  b2 text := $q$count(*) filter (where not cmn_ok) aos_dif,
                 count(*) filter (where cargada and not ficha) falta_ficha, count(*) filter (where cargada and fisica is not true) falta_fisica,
                 count(*) filter (where cargada and not cuadra) falta_cuadre, count(*) filter (where cargada and not cmn_ok) falta_cmn,$q$;
begin
  if strpos(d, 'falta_cmn') > 0 then return; end if;
  if length(d) - length(replace(d, a1, '')) <> length(a1) or length(d) - length(replace(d, a2, '')) <> length(a2) then raise exception 'panel: no se encontró el texto a cambiar'; end if;
  execute replace(replace(d, a1, b1), a2, b2);
end $$;
