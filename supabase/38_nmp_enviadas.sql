-- 38_nmp_enviadas.sql · Panel OPP: qué centros de costo enviaron notas de modificación (22/12/2026). Re-ejecutable.
do $do$
declare d text := pg_get_functiondef('poi.cert_ext(jsonb,jsonb,text,integer)'::regprocedure); d2 text;
begin
  if d not like '%nmp_enviadas%' then
    d2 := replace(d, $a$'prog_mensual', poi.prog_mensual(per))$a$, $b$'prog_mensual', poi.prog_mensual(per),
      'nmp_enviadas', (select coalesce(jsonb_agg(to_jsonb(x) order by x.cc), '[]') from (select n.centro_costo cc, count(distinct n.numero) n,
          count(distinct n.numero) filter (where n.estado like 'EN REVISI%') pend from poi.nmp n where n.periodo = per and n.numero is not null group by 1) x))$b$);
    if d2 = d then raise exception 'cert_ext cambió: revisar el parche'; end if;
    execute d2;
  end if;
end $do$;
