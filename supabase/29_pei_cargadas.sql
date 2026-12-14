-- 29_pei_cargadas.sql · PROPUESTA (no aplicada)
-- Pedido de Renee (2026-12-14): en el PEI, «Actividades cargadas» se cuenta con la misma
-- regla que el panel (script 28): una actividad está cargada solo si tiene al menos un
-- recurso ACTIVO del PA 3 con monto en 2027, 2028 o 2029. Antes bastaba con que la
-- actividad se hubiera guardado alguna vez (poi.ao.actualizado no nulo).
-- Solo cambia ese conteo en poi.pei_json(per). No cambia datos. Se puede volver a ejecutar.

create or replace function poi.pei_json(per integer)
 returns jsonb
 language sql
 stable
as $function$
  with g as (
    select a.cod_aei, count(distinct a.id_ao) aos,
           count(distinct a.id_ao) filter (where exists (
             select 1 from poi.pm3_recurso q
              where q.id_ao = a.id_ao and q.estado = 'ACTIVA'
                and coalesce(q.total_a1, 0) + coalesce(q.total_a2, 0) + coalesce(q.total_a3, 0) > 0)) cargadas,
           jsonb_agg(distinct a.centro_costo) ccs,
           coalesce(sum(r.total_a1) filter (where r.estado = 'ACTIVA'), 0) prio,
           coalesce(sum(r.total_a1) filter (where r.estado = 'DEMANDA ADICIONAL'), 0) nopri
      from poi.ao a left join poi.pm3_recurso r on r.id_ao = a.id_ao and r.estado in ('ACTIVA', 'DEMANDA ADICIONAL')
     where a.periodo = per group by a.cod_aei
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'codigo', e.codigo, 'tipo', e.tipo, 'oei', e.oei, 'descripcion', e.descripcion, 'prioridad', e.prioridad,
           'responsable', e.responsable, 'pgg', e.pgg,
           'aos', coalesce(g.aos, 0), 'cargadas', coalesce(g.cargadas, 0), 'ccs', coalesce(g.ccs, '[]'), 'prio', coalesce(g.prio, 0), 'nopri', coalesce(g.nopri, 0),
           'indicadores', coalesce((select jsonb_agg(jsonb_build_object('nombre', i.nombre, 'linea_anio', i.linea_anio, 'linea_valor', i.linea_valor,
                                                                        'logros', i.logros, 'responsable', i.responsable) order by i.orden)
                                      from poi.pei_indicador i where i.codigo = e.codigo), '[]')
         ) order by e.oei, case when e.tipo = 'OEI' then 0 else 1 end, e.prioridad), '[]')
    from poi.pei_elemento e left join g on g.cod_aei = e.codigo
$function$;
