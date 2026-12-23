-- 46. Diferencias con el CMN causadas por una NMP aprobada (23/12/2026)
-- Una actividad que cuadraba con el CMN no deja de estar completa porque la OPP aprobó una nota: se avisa que falta actualizar el CMN.
-- Las diferencias que no se explican por una NMP siguen contando como «Falta cuadre CMN».
-- Además, el panel compara el PA 3 con el techo vigente (Ley + NMP aprobadas), como ya lo hace la pantalla del área.
-- No cambia datos. Se puede volver a ejecutar.
create or replace function poi.cmn_dif_det(per integer)
 returns table(centro_costo text, id_ao text, clasificador text, notas text)
 language sql stable
as $function$
  with cg as (
    select m.centro_costo, max(c.fecha) fecha from poi.cmn m join poi.cmn_carga c on c.id = m.carga
     where m.periodo = per and m.vigente and m.anio = per group by 1
  ),
  n as (
    select x.id_ao, poi.clasif_key(x.clasificador) ck,
           sum(x.credito - x.anulacion) tot, string_agg(distinct x.numero, ', ') notas,
           coalesce(sum(x.credito - x.anulacion) filter (where x.resuelto > cg.fecha), 0) post,
           string_agg(distinct x.numero, ', ') filter (where x.resuelto > cg.fecha) notas_post
      from poi.nmp x join cg on cg.centro_costo = x.centro_costo
     where x.periodo = per and x.estado = 'APROBADO' group by 1, 2
  )
  -- «notas» lleva las NMP que explican la diferencia: sin ellas, el PA 3 cuadraría con el CMN
  select q.centro_costo, q.id_ao, q.clasificador,
         case when n.post <> 0 and (abs(q.cmn - (q.prio - n.post)) <= 1 or abs(q.cmn - (q.prio + q.nopri - n.post)) <= 1) then n.notas_post
              when n.tot <> 0 and (abs(q.cmn - (q.prio - n.tot)) <= 1 or abs(q.cmn - (q.prio + q.nopri - n.tot)) <= 1) then n.notas end
    from poi.cmn_cuadre(per) q
    join cg on cg.centro_costo = q.centro_costo
    left join n on n.id_ao = q.id_ao and n.ck = poi.clasif_key(q.clasificador)
   where q.anio = per
     and not (abs(q.cmn - (q.prio + q.nopri)) <= 1 or abs(q.cmn - q.prio) <= 1)
$function$;
revoke all on function poi.cmn_dif_det(integer) from public, anon, authenticated;

create or replace function poi.cmn_dif(per integer)
 returns table(centro_costo text, id_ao text)
 language sql stable
as $function$
  select d.centro_costo, d.id_ao from poi.cmn_dif_det(per) d where d.notas is null
$function$;

do $m$
declare d text; a text; f regprocedure;
begin
  -- Datos del área
  select oid::regprocedure into f from pg_proc where pronamespace = 'poi'::regnamespace and proname = 'datos_ext';
  d := pg_get_functiondef(f);
  if position('nmp_aos' in d) = 0 then
    a := d;
    d := replace(d, $q$'dif_aos', coalesce($q$, $q$'nmp_aos', coalesce((select jsonb_agg(jsonb_build_object('id_ao', z.id_ao, 'notas', z.notas)) from (select v.id_ao, string_agg(distinct v.notas, ', ') notas from poi.cmn_dif_det(per) v where v.centro_costo = cc and v.notas is not null group by 1) z), '[]'),
           'dif_aos', coalesce($q$);
    if d = a then raise exception 'datos_ext: no se encontró el punto'; end if;
    execute d;
  end if;
  -- Pestaña CMN
  d := pg_get_functiondef('poi.cmn_vista(jsonb,text,integer)'::regprocedure);
  if position('cmn_dif_det' in d) = 0 then
    a := d;
    d := replace(d, $q$      'resumen', coalesce(($q$, $q$      'nmp', coalesce((select jsonb_agg(jsonb_build_object('cc', v.centro_costo, 'id_ao', v.id_ao, 'clasificador', v.clasificador, 'notas', v.notas)) from poi.cmn_dif_det(per) v where v.notas is not null), '[]'),
      'resumen', coalesce(($q$);
    if d = a then raise exception 'cmn_vista: no se encontró el punto 1'; end if;
    a := d;
    d := replace(d, $q$    'filas', coalesce(($q$, $q$    'nmp', coalesce((select jsonb_agg(jsonb_build_object('cc', v.centro_costo, 'id_ao', v.id_ao, 'clasificador', v.clasificador, 'notas', v.notas)) from poi.cmn_dif_det(per) v where v.centro_costo = cc and v.notas is not null), '[]'),
    'filas', coalesce(($q$);
    if d = a then raise exception 'cmn_vista: no se encontró el punto 2'; end if;
    execute d;
  end if;
  -- Panel OPP
  d := pg_get_functiondef('poi.panel(integer)'::regprocedure);
  if position('cmn_nmp' in d) = 0 then
    a := d;
    d := replace(d, $q$select p.id_ao, p.apm_a1, p.apm_a2,$q$, $q$select p.id_ao, p.apm_a1 + coalesce((select sum(m.credito - m.anulacion) from poi.nmp m where m.llave = p.llave and m.estado = 'APROBADO'), 0) apm_a1, p.apm_a2,$q$);
    if d = a then raise exception 'panel: no se encontró el punto 1'; end if;
    a := d;
    d := replace(d, $q$  difs as (select * from poi.cmn_dif(per)),$q$, $q$  dets as materialized (select * from poi.cmn_dif_det(per)),
  difs as (select t.centro_costo, t.id_ao from dets t where t.notas is null),$q$);
    if d = a then raise exception 'panel: no se encontró el punto 2'; end if;
    a := d;
    d := replace(d, $q$'cmn_difs', x.aos_dif,$q$, $q$'cmn_difs', x.aos_dif, 'cmn_nmp', (select count(distinct t.id_ao) from dets t where t.centro_costo = x.centro_costo and t.notas is not null),$q$);
    if d = a then raise exception 'panel: no se encontró el punto 3'; end if;
    execute d;
  end if;
end $m$;
