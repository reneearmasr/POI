-- 31_cmn_dif_primer_anio.sql · El cuadre CMN para «Completa» se mide solo con el primer año (Renee, 16/12/2026)
-- Antes, una meta quedaba «Falta cuadre CMN» si el CMN del SIGA traía 2028–2029 y el PA 3 los tenía en 0,
-- aunque 2027 cuadrara (la pestaña CMN mostraba «Todo cuadra»). Igual que la meta física y el PA 3 (14/12/2026).
create or replace function poi.cmn_dif(per integer)
 returns table(centro_costo text, id_ao text)
 language sql stable
as $function$
  select q.centro_costo, q.id_ao
    from poi.cmn_cuadre(per) q
   where q.anio = per
     and exists (select 1 from poi.cmn m where m.periodo = per and m.vigente and m.centro_costo = q.centro_costo and m.anio = q.anio)
     and not (abs(q.cmn - (q.prio + q.nopri)) <= 1 or abs(q.cmn - q.prio) <= 1)
$function$;
