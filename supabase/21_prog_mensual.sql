-- 21 · Programación mensual resultante de las unidades orgánicas (pestaña Programación, vista general de OPP)
-- Suma por centro de costo y genérica de gasto los meses del año 1 de los recursos priorizados del PA 3.
-- Se entrega en `datos` (OPP sin centro de costo) como `prog_mensual`. Ejecutar después de 20; re-ejecutable.

create or replace function poi.prog_mensual(per int) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('cc', y.cc, 'gen', y.gen, 'm', to_jsonb(y.m), 'total', y.total) order by y.cc, y.gen), '[]')
    from (select x.cc, x.gen, array_agg(x.v order by x.i) m, sum(x.v) total
            from (select r.centro_costo cc, left(coalesce(r.clasificador, ''), 3) gen, i, sum(coalesce(r.m_a1[i], 0)) v
                    from poi.pm3_recurso r cross join generate_series(1, 12) i
                   where r.periodo = per and r.estado = 'ACTIVA'
                   group by 1, 2, 3) x
           group by x.cc, x.gen) y
$$;

do $do$ declare d text; begin
  d := pg_get_functiondef('poi.cert_ext'::regproc);
  if position('prog_mensual' in d) = 0 then
    d := replace(d, $q$return r || jsonb_build_object('cert_bandeja', poi.cert_json('*', per));$q$,
                    $q$return r || jsonb_build_object('cert_bandeja', poi.cert_json('*', per), 'prog_mensual', poi.prog_mensual(per));$q$);
    if position('prog_mensual' in d) = 0 then raise exception 'cert_ext: no se aplicó'; end if;
    execute d;
  end if;
end $do$;
