-- 39_nmp_firma.sql · Nota de modificación para la firma del jefe del área (22/12/2026). Re-ejecutable.
-- nmp_anexos agrega: unidad orgánica, fecha y responsable de la aprobación, versión y nombres de producto y actividad.
do $do$
declare d text := pg_get_functiondef('poi.nmp_anexos(jsonb,jsonb)'::regprocedure); d2 text; d3 text;
begin
  if d not like '%aprobado_por%' then
    d2 := replace(d, $a$'numero', v_num, 'cc', v_cc, 'anio', per::text,$a$, $b$'numero', v_num, 'cc', v_cc, 'anio', per::text,
    'uo', (select coalesce(max(a.unidad_organica), '') from poi.ao a where a.centro_costo = v_cc and a.periodo = per),
    'aprobado', (select coalesce(to_char(max(resuelto) at time zone 'America/Lima', 'DD/MM/YYYY HH24:MI'), '') from poi.nmp where numero = v_num and estado = 'APROBADO'),
    'aprobado_por', (select coalesce(max(coalesce(u.nombre, n.resuelto_por)), '') from poi.nmp n left join poi.usuario u on u.usuario = n.resuelto_por where n.numero = v_num and n.estado = 'APROBADO'),
    'version', (select coalesce(max(version_poi), '') from poi.nmp where numero = v_num),$b$);
    d3 := replace(d2, $a$'finalidad', coalesce(a.finalidad, ''),$a$, $b$'producto_nombre', coalesce(a.producto, ''), 'actividad_nombre', coalesce(substring(a.actividad_efp from '\.(.*)$'), ''),
                'finalidad', coalesce(a.finalidad, ''),$b$);
    if d2 = d or d3 = d2 then raise exception 'nmp_anexos cambió: revisar el parche'; end if;
    execute d3;
  end if;
end $do$;
